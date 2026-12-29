import 'dart:async';
import 'package:tunomize/data/services/batch_tags.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tunomize/data/repositories/playlists_repository.dart';
import 'package:tunomize/data/services/database_service.dart';
import 'package:tunomize/data/services/listening_log.dart';
import 'package:tunomize/domain/models/smart_rule.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/home/widgets/listening_stats.dart';

class _Database extends DatabaseService {
  @override
  final database = databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
}

void main() {
  sqfliteFfiInit();
  late _Database service;
  late Database db;
  setUp(() async {
    service = _Database();
    db = await service.database;
    addTearDown(db.close);
  });
  test(
    'personal tags survive metadata rescans and work without an audio file',
    () async {
      await service.createTables(db, 13);
      final song = Track(
        title: 'Song',
        artist: 'Artist',
        path: 'missing.mp3',
        duration: Duration.zero,
        genres: ['Rock'],
      );
      final record = {
        'path': song.path,
        'title': song.title,
        'artist': song.artist,
        'genres': song.genres,
        'modifiedAt': 1,
      };
      await service.cacheTrackMetadataBatch([record]);
      await saveBatchTags(
        service,
        song,
        TagChanges(tags: Track.parseTags(' Focus, focus, ,Run ')),
      );
      await saveBatchTags(
        service,
        song,
        const TagChanges(tags: ['run', 'Trip']),
      );
      expect(song.tags, ['Focus', 'Run', 'Trip']);
      expect(song.genres, ['Rock']);
      await service.cacheTrackMetadataBatch([record]);
      expect(
        (await service.getCachedTracks()).single['tags'],
        '["Focus","Run","Trip"]',
      );
      final rule = SmartRule.decode(
        const SmartRule(tag: 'focus', genre: 'Rock').encode(),
      );
      expect(rule.matches(song, (_) => false), isTrue);
      expect(rule.matches(song.clone()..tags = [], (_) => false), isFalse);
    },
  );
  test('v11 migration preserves saved playlists and membership', () async {
    await db.execute(
      'CREATE TABLE playlists(id INTEGER PRIMARY KEY,name TEXT,image BLOB)',
    );
    await db.execute(
      'CREATE TABLE playlist_tracks(playlistId INTEGER,trackPath TEXT,position INTEGER)',
    );
    await db.rawInsert("INSERT INTO playlists(id,name) VALUES (7,'Road')");
    await db.rawInsert("INSERT INTO playlist_tracks VALUES(7,'a',0)");
    await service.migratePersonalization(db);
    expect((await service.getPlaylists()).single['smartRule'], isNull);
    expect(await service.getPlaylistTrackPaths(7), ['a']);
    expect(await service.listeningDays(), isEmpty);
  });
  test(
    'smart rules survive reload and follow likes, play counts and edits',
    () async {
      await service.createTables(db, 12);
      final song = Track(
        path: 'a',
        title: 'One',
        artist: 'Sky Blue',
        genres: ['Jazz', 'Pop'],
        year: DateTime(2001),
        duration: Duration.zero,
      );
      final library = [
        song,
        song.clone()
          ..path = 'b'
          ..year = null,
      ];
      final repo = PlaylistsRepository(
        databaseService: service,
        tracks: () => library,
      );
      addTearDown(repo.dispose);
      await repo.saveSmart(
        'Mix',
        const SmartRule(
          artist: 'blue',
          genre: 'jazz',
          fromYear: 2001,
          toYear: 2001,
          minPlays: 0,
          maxPlays: 0,
          liked: true,
        ),
      );
      await repo.initialize();
      final mix = repo.playlists.firstWhere((p) => p.name == 'Mix');
      expect(repo.tracksFor(mix), isEmpty);
      await repo.toggleLiked(song);
      await repo.likeTracks(library);
      expect(library.every(repo.isLiked), isTrue);
      await repo.create('Manual');
      final before = repo.playlists.firstWhere((p) => p.name == 'Manual');
      await repo.addTracks(
        repo.playlists.firstWhere((p) => p.name == 'Manual'),
        [...library, song],
      );
      expect(repo.playlists.firstWhere((p) => p.name == 'Manual').trackPaths, [
        'a',
        'b',
      ]);
      final after = repo.playlists.firstWhere((p) => p.name == 'Manual');
      expect(await repo.undoAddition(before, after), isTrue);
      final restored = repo.playlists.firstWhere((p) => p.name == 'Manual');
      expect(restored.trackPaths, isEmpty);
      await repo.addTrack(restored, song);
      expect(await repo.undoAddition(before, after), isFalse);
      expect(repo.playlists.firstWhere((p) => p.name == 'Manual').trackPaths, [
        'a',
      ]);
      expect(repo.tracksFor(mix), [song]);
      expect(repo.playlists.firstWhere((p) => p.id == mix.id).trackPaths, [
        'a',
      ]);
      song.playCount++;
      expect(repo.tracksFor(mix), isEmpty);
      await expectLater(repo.addTrack(mix, song), throwsStateError);
      await expectLater(
        repo.saveSmart('Mix', const SmartRule()),
        throwsStateError,
      );
      await repo.saveSmart(
        'Played',
        const SmartRule(minPlays: 1),
        editing: mix,
      );
      await repo.initialize();
      expect(repo.playlists.firstWhere((p) => p.name == 'Played').trackPaths, [
        'a',
      ]);
      await repo.delete(mix);
      expect(repo.playlists.any((p) => p.id == mix.id), isFalse);
    },
  );
  test(
    'daily counts share the lifetime count transaction and group by month',
    () async {
      await service.createTables(db, 12);
      await db.insert('tracks', {'path': 'a'});
      expect(await service.incrementTrackPlayCount('a'), 1);
      expect(await service.incrementTrackPlayCount('a'), 2);
      expect((await service.listeningDays()).single['plays'], 2);
      await service.addListeningTime('2020-12-31', 2300);
      await service.addListeningTime('2020-12-31', 700);
      await service.addListeningTime('2020-12-01', 1000);
      await service.addListeningTime('2021-01-01', 10);
      final totals = aggregateDays(
        await service.listeningDays(),
        monthly: true,
      );
      expect(totals['2020-12']?.ms, 4000);
      expect(totals['2021-01']?.ms, 10);
    },
  );
  test('only ready playback advances the listening clock', () async {
    await service.createTables(db, 12);
    final states = StreamController<PlayerState>(sync: true);
    final log = ListeningLog(service, states.stream);
    addTearDown(states.close);
    addTearDown(log.dispose);
    states.add(PlayerState(true, ProcessingState.buffering));
    await Future<void>.delayed(const Duration(milliseconds: 15));
    expect(await log.days(), isEmpty);
    states.add(PlayerState(true, ProcessingState.ready));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    states.add(PlayerState(false, ProcessingState.ready));
    final saved = await log.days();
    expect(saved.first['millis'], greaterThan(0));
    await Future<void>.delayed(const Duration(milliseconds: 15));
    expect(await log.days(), saved);
  });
}
