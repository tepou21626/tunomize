import 'dart:convert';
import 'dart:typed_data';
import 'dart:io';
import 'package:tunomize/data/repositories/playlists_repository.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/data/services/storage_service.dart';
import 'package:tunomize/data/services/file_service.dart';
import 'package:tunomize/data/repositories/tracks_repository.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tunomize/data/services/database_service.dart';

class _TestDatabase extends DatabaseService {
  final _db = databaseFactoryFfi.openDatabase(inMemoryDatabasePath);

  @override
  Future<Database> get database => _db;
}

class _Files extends FileService {
  @override
  Future<List<Map<String, Object?>>> loadTrackMetadataBatch(
    List<String> paths,
  ) async => [
    for (final path in paths) {'path': path, 'title': 'Song', 'artist': 'Band'},
  ];
}

class _BlockedFiles extends FileService {
  bool granted = false;
  bool allow = false;
  final requests = <List<String>>[];
  @override
  Future<bool> requestGenreWrites(List<String> paths) async {
    requests.add(paths);
    return granted = allow;
  }

  @override
  Future<void> replaceGenres(
    String path,
    List<String> expected,
    List<String> replacement,
  ) async {
    if (!granted) {
      throw FileSystemException("blocked", path, const OSError("denied", 13));
    }
    await super.replaceGenres(path, expected, replacement);
  }
}

class _Folders extends Fake implements StorageService {
  List<String> paths = [];
  @override
  Future<List<String>> loadMusicDirectories() async => paths;
}

void main() {
  sqfliteFfiInit();
  test(
    'deleting a genre updates SQLite and MP3 tags across the library',
    () async {
      final service = _TestDatabase();
      final db = await service.database;
      addTearDown(db.close);
      await service.createTables(db, 11);
      final files = _BlockedFiles();
      final dir = Directory('build/test-fixtures/genre-tags').absolute
        ..createSync(recursive: true);
      for (final name in ['one', 'two', 'three']) {
        final file = File('${dir.path}/$name.mp3');
        file.writeAsBytesSync([
          ...'ID3'.codeUnits,
          4,
          0,
          0,
          0,
          0,
          0,
          0,
          for (var i = 0; i < 30; i++) ...[
            0xff,
            0xfb,
            0x90,
            0x00,
            ...List.filled(413, 0),
          ],
        ]);
        final track = files.loadTrackDataFromPath(file.path)
          ..title = name
          ..genres = switch (name) {
            'one' => ['Jazz', 'Rock'],
            'two' => ['JAZZ'],
            _ => ['Pop'],
          };
        expect(files.editTrackMetadata(file.path, track), isTrue);
      }
      final repo = TracksRepository(
        fileService: files,
        databaseService: service,
        storageService: _Folders()..paths = [dir.path],
      );
      await repo.initialized;
      expect(repo.tracks, hasLength(3));
      final tagged = repo.tracks.singleWhere((track) => track.title == 'one');
      await repo.editTags(tagged, ['Jazz', 'Rock']);
      expect(await repo.deleteTag('ROCK'), 0);
      expect(tagged.tags, ['Jazz']);
      expect(tagged.genres, contains('Rock'));
      expect(files.loadTrackDataFromPath(tagged.path).genres, contains('Rock'));
      expect(await repo.deleteGenre("jazz"), hasLength(2));
      expect(
        files.requests.single,
        unorderedEquals(
          repo.tracks.where((t) => t.title != "three").map((t) => t.path),
        ),
      );
      expect(tagged.genres, contains("Jazz"));
      expect(files.loadTrackDataFromPath(tagged.path).genres, contains("Jazz"));
      files.allow = true;
      expect(await repo.deleteGenre("jazz"), isEmpty);
      expect(files.requests, hasLength(2));
      expect(tagged.tags, ['Jazz']);
      expect(
        (await db.query(
          'tracks',
          where: 'path=?',
          whereArgs: [tagged.path],
        )).single['tags'],
        jsonEncode(['Jazz']),
      );
      for (final track in repo.tracks) {
        final expected = switch (track.title) {
          'one' => ['Rock'],
          'two' => <String>[],
          _ => ['Pop'],
        };
        expect(track.genres, expected);
        expect(files.loadTrackDataFromPath(track.path).genres, expected);
        final row = (await db.rawQuery(
          'SELECT genres FROM trackMetadata WHERE title = ?',
          [track.title],
        )).single;
        expect(row['genres'], jsonEncode(expected));
      }
      final rock = repo.tracks.singleWhere((track) => track.title == 'one');
      await db.execute(
        "CREATE TRIGGER fail_write BEFORE UPDATE ON trackMetadata BEGIN SELECT RAISE(ABORT, 'test'); END",
      );
      expect((await repo.deleteGenre("Rock")).keys, [rock]);
      expect(rock.genres, ['Rock']);
      expect(files.loadTrackDataFromPath(rock.path).genres, ['Rock']);
      await db.execute('DROP TRIGGER fail_write');
      final external = rock.clone()..genres = ['Rock', 'Folk'];
      expect(files.editTrackMetadata(rock.path, external), isTrue);
      expect((await repo.deleteGenre("Rock")).keys, [rock]);
      expect(files.loadTrackDataFromPath(rock.path).genres, external.genres);
    },
  );
  test('playlist artwork survives track changes, rename and reload', () async {
    final service = _TestDatabase();
    final db = await service.database;
    addTearDown(db.close);
    await service.createTables(db, 10);
    final repo = PlaylistsRepository(
      databaseService: service,
      tracks: () => [],
    );
    addTearDown(repo.dispose);
    await repo.create('Mix');
    final mix = repo.playlists.last;
    final image = Uint8List(2600000)..last = 42;
    await expectLater(
      repo.saveArtwork(repo.playlists.first, image),
      throwsStateError,
    );
    await repo.saveArtwork(mix, image);
    await repo.addTrack(
      mix,
      Track(
        title: 'Song',
        artist: '',
        duration: Duration.zero,
        path: 'song.mp3',
      ),
    );
    await repo.rename(repo.playlists.last, 'Road trip');
    expect(repo.playlists.last.image, same(image));
    await repo.initialize();
    final saved = repo.playlists.singleWhere((p) => p.id == mix.id);
    expect(saved.name, 'Road trip');
    expect(saved.trackPaths, ['song.mp3']);
    expect(saved.image!.length, image.length);
    expect(saved.image!.last, 42);
  });
  test('old files get import dates only on addition and re-addition', () async {
    final service = _TestDatabase();
    final db = await service.database;
    addTearDown(db.close);
    await service.createTables(db, 7);
    final dir = await Directory.systemTemp.createTemp('imports');
    addTearDown(() => dir.delete(recursive: true));
    final file = await File(
      '${dir.path}${Platform.pathSeparator}old.mp3',
    ).create();
    await file.setLastModified(DateTime(2000));
    final folders = _Folders()..paths = [dir.path];
    final repo = TracksRepository(
      fileService: _Files(),
      databaseService: service,
      storageService: folders,
    );
    await repo.initialized;
    final first = repo.tracks.single.addedAt;
    expect(
      first.isAfter(DateTime.now().subtract(const Duration(minutes: 1))),
      isTrue,
    );
    await file.setLastModified(DateTime(2001));
    await repo.refreshMusicDirectories();
    expect(repo.tracks.single.addedAt, first);
    expect(repo.addedTimes.value[file.path], first);
    folders.paths = [];
    await repo.refreshMusicDirectories();
    expect(repo.addedTimes.value, isEmpty);
    folders.paths = [dir.path];
    await repo.refreshMusicDirectories();
    expect(repo.tracks.single.addedAt.isAfter(first), isTrue);
    expect(
      (await service.getTrackDtoFromFilePath(file.path))!.addedAt,
      repo.tracks.single.addedAt.millisecondsSinceEpoch,
    );
    final playlist = await service.createPlaylist('Saved');
    await service.setPlaylistTrackPaths(playlist, [file.path]);
    final image = Uint8List(2600000)..last = 42;
    await repo.saveArtwork(repo.tracks.single, image);
    await repo.refreshMusicDirectories();
    expect(repo.tracks.single.artworkRevision, greaterThan(0));
    expect((await repo.artwork(file.path))!.last, 42);
    expect(await repo.deleteFile(file.path), isTrue);
    expect(await file.exists(), isFalse);
    expect(repo.tracks, isEmpty);
    expect(repo.addedTimes.value, isEmpty);
    expect(await service.getPlaylistTrackPaths(playlist), isEmpty);
    expect(await repo.artwork(file.path), isNull);
  });
  test('name repairs and metadata refresh preserve play counts', () async {
    final service = _TestDatabase();
    final db = await service.database;
    addTearDown(db.close);
    await service.createTables(db, 6);
    final song = {
      'path': 'a.mp3',
      'artist': 'Unknown Artist',
      'title': '',
      'modifiedAt': 1,
    };
    await service.cacheTrackMetadataBatch([song]);
    await db.update('trackMetadata', {'playCount': 7});
    final id = (await service.getCachedTracks()).single['id'];
    await service.repairTrackNames([
      {'id': id, 'title': 'Recovered', 'artistName': 'Artist'},
    ]);
    expect((await service.getCachedTracks()).single['title'], 'Recovered');
    await service.cacheTrackMetadataBatch([
      {
        ...song,
        'title': 'Edited',
        'modifiedAt': 2,
        'trackNumber': 12,
        'discNumber': 2,
      },
    ]);
    final row = (await service.getCachedTracks()).single;
    expect(row['playCount'], 7);
    expect(row['title'], 'Edited');
    expect(row['trackNumber'], 12);
    expect(row['discNumber'], 2);
    expect(row['modifiedAt'], 2);
  });
  test(
    'large covers survive chunk boundaries and case-insensitive lookup',
    () async {
      final service = _TestDatabase();
      final db = await service.database;
      addTearDown(db.close);
      await db.execute(
        'CREATE TABLE albums (name TEXT PRIMARY KEY, image BLOB)',
      );
      final bytes = Uint8List(3 * 1024 * 1024);
      bytes[262144] = 42;
      bytes.last = 98;
      await service.cacheAlbumImage('Cover', bytes);
      final restored = await service.getAlbumImage('cover');
      expect(restored?.length, bytes.length);
      expect(restored?[262144], 42);
      expect(restored?.last, 98);
    },
  );

  test('track pages include the final partial batch without repeats', () async {
    final service = _TestDatabase();
    final db = await service.database;
    addTearDown(db.close);
    await db.execute(
      'CREATE TABLE tracks (id INTEGER PRIMARY KEY, path TEXT, modifiedAt INTEGER)',
    );
    await db.execute(
      'CREATE TABLE trackMetadata (trackId, title, artistName, albumName, year, durationMicros, genres, playCount)',
    );
    await db.execute('INSERT INTO tracks (id) VALUES (1), (3), (9)');
    await service.migrateLibraryDates(db);
    await db.update('tracks', {'modifiedAt': 456});
    await service.migrateTrackNumbers(db);
    await db.update('tracks', {'addedAt': 123}, where: 'id = 3');
    final before = DateTime.now().millisecondsSinceEpoch;
    await service.fillMissingAddedDates(db);
    final first = await service.getCachedTracks(limit: 2);
    expect(
      first.first['addedAt'],
      inInclusiveRange(before, DateTime.now().millisecondsSinceEpoch),
    );
    expect(first.last['addedAt'], 123);
    expect(first.last['modifiedAt'], isNull);
    expect(first.first['inLibrary'], 1);
    expect(first.map((row) => row['id']), [1, 3]);
    final last = await service.getCachedTracks(afterId: 3, limit: 2);
    expect(last.single['id'], 9);
    expect(await service.getCachedTracks(afterId: 9), isEmpty);
  });
  test('artwork reads preserve every entry across page boundaries', () async {
    final service = _TestDatabase();
    final db = await service.database;
    addTearDown(db.close);
    for (final table in ['albums', 'artists']) {
      await db.execute(
        'CREATE TABLE $table (name TEXT PRIMARY KEY, image BLOB)',
      );
      final expected = <String, Uint8List?>{};
      for (var i = 8; i >= 0; i--) {
        final name = "It's track $i";
        final image = i == 4 ? null : Uint8List.fromList([i]);
        expected[name] = image;
        await db.insert(table, {'name': name, 'image': image});
      }
      final actual = table == 'albums'
          ? await service.getAlbumImages()
          : await service.getArtistImages();
      expect(actual, expected);
    }
  });
}
