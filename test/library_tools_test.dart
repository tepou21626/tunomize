import 'package:tunomize/data/services/library_maintenance.dart';
import 'dart:io';
import 'dart:convert';
import 'package:tunomize/data/services/library_sync.dart';
import 'package:tunomize/data/services/device_transfer.dart';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tunomize/data/repositories/playlists_repository.dart';
import 'package:tunomize/data/services/database_service.dart';
import 'package:tunomize/data/services/file_service.dart';
import 'package:tunomize/data/services/batch_tags.dart';
import 'package:tunomize/data/services/library_scan.dart';
import 'package:tunomize/data/services/library_backup.dart';
import 'package:tunomize/domain/models/playlist.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/domain/models/smart_rule.dart';

class _Database extends DatabaseService {
  _Database([String path = inMemoryDatabasePath])
    : database = databaseFactoryFfi.openDatabase(path);
  @override
  final Future<Database> database;
}

Track song(String path) => Track(
  path: path,
  title: 'Dawn',
  artist: 'Sky',
  duration: const Duration(minutes: 2),
);
void main() {
  sqfliteFfiInit();
  late Directory folder;
  late _Database service;
  late Database db;
  setUp(() async {
    folder = await Directory.systemTemp.createTemp('tunomize-tools-');
    addTearDown(() => folder.delete(recursive: true));
    service = _Database();
    db = await service.database;
    addTearDown(db.close);
    await service.createTables(db, 12);
  });
  test(
    'queue handoff uses content IDs and deletion history requires opt-in',
    () async {
      final t = song('${folder.path}/private.mp3');
      await File(t.path).writeAsString('sample');
      final index = await SongIndex.build([t], (_) {});
      await db.insert('deletedAudio', {'hash': 'a' * 64, 'size': 15});
      for (final consent in [false, true]) {
        await shareLibraryData(
          index,
          [t],
          [],
          service,
          [],
          full: true,
          shareDeletions: consent,
          queue: [t, t],
          current: 1,
          positionMs: 1234,
        );
        final bytes = await index.data['manifest']!();
        expect(utf8.decode(bytes), isNot(contains('private.mp3')));
        final prefs = jsonDecode(utf8.decode(bytes))['settings'] as Map;
        expect(prefs.containsKey('removed'), consent);
        expect(prefs['queue']['position'], 1234);
        expect(prefs['queue']['songs'], [
          index.songs.single.hash,
          index.songs.single.hash,
        ]);
      }
    },
  );
  test('independent plays merge once including repeated transfers', () async {
    await db.insert('tracks', {'path': 'here'});
    await service.incrementTrackPlayCount('here');
    final bytes = encodeLibrary(
      [song('hash')..playCount = 1],
      [],
      [],
      {
        'assets': [],
        'events': [
          ['a' * 32, 'hash', '2026-01-01'],
        ],
      },
    );
    for (var i = 0; i < 2; i++) {
      final plan = LibrarySync.read(bytes, {'hash': song('here')}, []).plan;
      await plan.merge(service);
      expect((await db.query('trackMetadata')).single['playCount'], 2);
      expect((await service.playEvents()).length, 2);
    }
  });
  test(
    'v13 migration retains counts, retries failed reads and records plays',
    () async {
      await db.execute('DROP TABLE playEvents');
      await db.insert('tracks', {'path': 'song', 'modifiedAt': 10});
      await db.insert('trackMetadata', {
        'trackId': 1,
        'durationMicros': 0,
        'playCount': 3,
      });
      await service.migratePlayEvents(db);
      expect((await db.query('tracks')).single['modifiedAt'], isNull);
      expect(await service.incrementTrackPlayCount('song'), 4);
    },
  );
  test(
    'recover moved files and export copies without overwriting originals',
    () async {
      final from = '${folder.path}/gone/a.mp3', to = '${folder.path}/a.mp3';
      await File(to).writeAsString('original');
      await db.insert('tracks', {'path': from, 'inLibrary': 0});
      await db.insert('tracks', {'path': to});
      for (final i in [1, 2]) {
        await db.insert('trackMetadata', {
          'trackId': i,
          'durationMicros': 120000000,
        });
        await service.incrementTrackPlayCount(i == 1 ? from : to);
      }
      final link = (await movedSongs(db, [song(to)])).single;
      await relinkSong(db, link);
      expect((await db.query('trackMetadata')).single['playCount'], 2);
      expect(
        (await service.playEvents()).every((r) => r['path'] == to),
        isTrue,
      );
      expect(
        await exportOrganized(folder, [song(to), song(to)], '{artist}/{title}'),
        1,
      );
      expect(await File(to).readAsString(), 'original');
    },
  );
  test(
    'sync uses content IDs, preserves local data and is repeatable',
    () async {
      final source = song('${folder.path}/source.mp3')..playCount = 8;
      final local = song('${folder.path}/local.mp3');
      await File(source.path).writeAsString('fixture');
      await File('${folder.path}/source.lrc').writeAsString('[00:01]test');
      final index = await SongIndex.build([source], (_) {});
      final id = index.songs.single.hash;
      final sender = _Database('${folder.path}/sender.db');
      final senderDb = await sender.database;
      addTearDown(senderDb.close);
      await sender.createTables(senderDb, 13);
      await sender.cacheArtistImage('Sky', Uint8List.fromList([1, 2]));
      final lists = [
        Playlist(id: 1, name: 'Mix', trackPaths: [source.path, 'private.mp3']),
        SystemPlaylist(
          id: 2,
          name: Playlist.likedSongsName,
          trackPaths: [source.path],
        ),
        const Playlist(id: 3, name: 'Private', trackPaths: ['private.mp3']),
      ];
      await shareLibraryData(
        index,
        [source],
        lists,
        sender,
        [
          {'day': '2026-01-01', 'millis': 400, 'plays': 4},
        ],
        full: false,
      );
      final bytes = await index.data['manifest']!();
      expect(utf8.decode(bytes), isNot(contains('source.mp3')));
      expect(utf8.decode(bytes), isNot(contains('Private')));
      await db.insert('tracks', {'id': 1, 'path': local.path});
      final repo = PlaylistsRepository(
        databaseService: service,
        tracks: () => [local],
      );
      addTearDown(repo.dispose);
      await repo.initialized;
      await repo.create('Mix');
      for (var i = 0; i < 2; i++) {
        final sync = LibrarySync.read(bytes, {id: local}, repo.playlists);
        expect(sync.plan.days, isEmpty);
        await sync.plan.merge(service);
        await sync.copyAssets(
          service,
          (key, limit) => index.data[key]!(),
          () {},
        );
        expect(sync.images, 1 - i);
        expect(sync.lyrics, 1 - i);
        await repo.initialize();
        expect(repo.playlists.singleWhere((p) => p.name == 'Mix').trackPaths, [
          local.path,
        ]);
        expect(repo.isLiked(local), isTrue);
        expect((await db.query('trackMetadata')).single['playCount'], 8);
        final file = File('${folder.path}/local.lrc');
        expect(await file.readAsString(), i == 0 ? '[00:01]test' : 'existing');
        expect(await service.artistImage('Sky'), i == 0 ? [1, 2] : [3]);
        await file.writeAsString('existing');
        await service.cacheArtistImage('Sky', Uint8List.fromList([3]));
      }
    },
  );
  test(
    'duplicate scan separates byte matches from same-size recordings',
    () async {
      final songs = <Track>[];
      for (final bytes in [
        [1, 2],
        [1, 2],
        [2, 1],
        [3, 4, 5],
      ]) {
        final f = await File(
          '${folder.path}/${songs.length}.mp3',
        ).writeAsBytes(bytes);
        songs.add(song(f.path));
      }
      songs[1].title = 'Different';
      songs[2].artist = ' SKY ';
      final result = await findDuplicates([
        ...songs,
        songs.first,
        song('missing.mp3'),
      ]);
      expect(
        result.exact.single.map((c) => c.song.path),
        songs.take(2).map((t) => t.path),
      );
      expect(result.similar.single.length, 3);
      expect(result.skipped, 1);
      final copies = result.exact.single;
      expect(await stillMatched(copies.first, copies, true), isTrue);
      await File(copies.last.song.path).writeAsBytes([3, 2]);
      expect(await stillMatched(copies.first, copies, true), isFalse);
    },
  );

  test(
    'batch changes selected tags only and restores bytes after database failure',
    () async {
      final file = await File('${folder.path}/one.mp3').writeAsBytes([
        ...'ID3'.codeUnits,
        4,
        0,
        0,
        0,
        0,
        0,
        0,
        for (int i = 0; i < 30; i++) ...[
          255,
          251,
          144,
          0,
          ...List.filled(413, 0),
        ],
      ]);
      final files = FileService();
      final track = files.loadTrackDataFromPath(file.path)
        ..title = 'Dawn'
        ..album = 'Keep'
        ..trackNumber = 4;
      expect(files.editTrackMetadata(file.path, track), isTrue);
      await db.insert('tracks', {'path': file.path});
      await saveBatchTags(
        service,
        track,
        const TagChanges(artist: 'Sky', year: 2003, genres: ['Rock', 'Pop']),
      );
      final saved = files.loadTrackDataFromPath(file.path);
      expect(
        [
          saved.artist,
          saved.album,
          saved.title,
          saved.trackNumber,
          saved.year?.year,
        ],
        ['Sky', 'Keep', 'Dawn', 4, 2003],
      );
      expect(saved.genres, ['Rock', 'Pop']);
      expect((await db.query('trackMetadata')).single['artistName'], 'Sky');
      final original = await file.readAsBytes();
      await db.execute(
        "CREATE TRIGGER refuse BEFORE UPDATE ON trackMetadata BEGIN SELECT RAISE(FAIL,'test'); END",
      );
      await expectLater(
        saveBatchTags(service, track, const TagChanges(album: 'Bad')),
        throwsStateError,
      );
      expect(await file.readAsBytes(), original);
      expect(
        await db.query('albums', where: 'name=?', whereArgs: ['Bad']),
        isEmpty,
      );
      expect(track.album, 'Keep');
      expect(await folder.list().length, 1);
    },
  );

  test(
    'backup merges moved tracks, rules, artwork, history and likes without duplication',
    () async {
      final old = song(r'C:\Music\Dawn.mp3')..playCount = 12;
      final current = song('/Music/Dawn.mp3');
      final repo = PlaylistsRepository(
        databaseService: service,
        tracks: () => [current],
      );
      await repo.initialized;
      addTearDown(repo.dispose);
      await repo.create('Mix');
      await db.insert('tracks', {'id': 1, 'path': current.path});
      await db.insert('trackMetadata', {'trackId': 1, 'playCount': 3});
      await service.addListeningTime('2026-01-02', 5000);
      final bytes = encodeLibrary(
        [old, song('absent.mp3')],
        [
          Playlist(
            id: 1,
            name: 'Mix',
            trackPaths: [old.path, 'absent.mp3'],
            image: Uint8List.fromList([1, 2]),
          ),
          Playlist(
            id: 2,
            name: 'Smart',
            trackPaths: [],
            rule: const SmartRule(minPlays: 2),
          ),
          SystemPlaylist(
            id: 3,
            name: Playlist.likedSongsName,
            trackPaths: [old.path],
          ),
        ],
        [
          {'day': '2026-01-02', 'millis': 4000, 'plays': 2},
        ],
        {'dark': true},
      );
      final plan = RestorePlan.read(bytes, [current], repo.playlists);
      expect(plan.relocated, 1);
      expect(plan.renamed, 1);
      expect(plan.missing, {'absent.mp3'});
      expect(plan.settings['dark'], true);
      await plan.merge(service);
      await repo.initialize();
      expect(repo.isLiked(current), isTrue);
      final mix = repo.playlists.firstWhere(
        (p) => p.name == 'Mix (restored 1)',
      );
      expect(mix.trackPaths, [current.path]);
      expect(mix.image, [1, 2]);
      expect(
        repo.playlists.firstWhere((p) => p.name == 'Smart').rule?.minPlays,
        2,
      );
      expect((await db.query('trackMetadata')).single['playCount'], 12);
      final again = RestorePlan.read(bytes, [current], repo.playlists);
      expect(again.lists, isEmpty);
      await again.merge(service);
      final day = (await service.listeningDays()).single;
      expect(day['millis'], 5000);
      expect(day['plays'], 2);
    },
  );
  test('malformed backup rejected and ambiguous paths skipped', () {
    expect(
      () => RestorePlan.read(Uint8List.fromList([123, 125]), [], []),
      throwsFormatException,
    );
    final bytes = encodeLibrary([song('c/song.mp3')], [], [], {});
    final plan = RestorePlan.read(bytes, [
      song('a/song.mp3'),
      song('b/song.mp3'),
    ], []);
    expect(plan.counts, isEmpty);
    expect(plan.missing, {'c/song.mp3'});
  });
  test('restore rolls back earlier changes if a later insert fails', () async {
    final track = song('new.mp3')..playCount = 8;
    await db.insert('tracks', {'path': track.path});
    final bytes = encodeLibrary(
      [track],
      [
        Playlist(id: 9, name: 'Import', trackPaths: [track.path]),
      ],
      [
        {'day': '2026-03-01', 'millis': 1000, 'plays': 1},
      ],
      {},
    );
    final plan = RestorePlan.read(bytes, [track], []);
    await db.execute(
      "CREATE TRIGGER refuse BEFORE INSERT ON listeningDays BEGIN SELECT RAISE(FAIL,'test'); END",
    );
    await expectLater(plan.merge(service), throwsA(isA<DatabaseException>()));
    expect(await db.query('playlists'), isEmpty);
    expect(await db.query('trackMetadata'), isEmpty);
    await db.execute('DROP TRIGGER refuse');
    await plan.merge(service);
    expect((await db.query('trackMetadata')).single['playCount'], 8);
  });
}
