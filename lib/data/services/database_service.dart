import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint, listEquals;
import 'package:sqflite/sqflite.dart' as native;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tunomize/domain/models/album_dto.dart';
import 'package:tunomize/domain/models/artist_dto.dart';
import 'package:tunomize/domain/models/music_directory_dto.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/domain/models/track_dto.dart';
import 'package:tunomize/domain/models/track_metadata_dto.dart';
import 'package:tunomize/util/utils.dart';

class DatabaseService {
  DatabaseService();

  Future<Database>? _opening;

  Future<Database> get database => _opening ??= _openDatabase();

  Future<Database> _openDatabase() async {
    final DatabaseFactory factory;
    final String directory;
    if (Platform.isAndroid || Platform.isIOS) {
      factory = native.databaseFactory;
      directory = await factory.getDatabasesPath();
    } else {
      sqfliteFfiInit();
      factory = databaseFactoryFfi;
      directory = Directory.current.path;
    }

    return factory.openDatabase(
      '$directory${Platform.pathSeparator}tunomize.db',
      options: OpenDatabaseOptions(
        version: 14,
        onCreate: createTables,
        onUpgrade: (db, oldVersion, newVersion) async {
          if (oldVersion < 13) {
            await db.execute('ALTER TABLE tracks ADD COLUMN tags TEXT');
          }
          if (oldVersion < 2) {
            await db.execute(SqlUtils.SQL_COMMAND_MIGRATE_TRACKS_V2);
            await db.execute(
              'DELETE FROM tracks WHERE id NOT IN '
              '(SELECT MIN(id) FROM tracks GROUP BY path)',
            );
            await db.execute(
              'CREATE UNIQUE INDEX IF NOT EXISTS tracks_path_unique ON tracks(path)',
            );
          }
          if (oldVersion < 3) {
            await db.execute(
              'ALTER TABLE trackMetadata ADD COLUMN durationMicros INTEGER',
            );
            await db.execute(
              'ALTER TABLE trackMetadata ADD COLUMN genres TEXT',
            );
          }
          if (oldVersion < 4) {
            await db.execute(SqlUtils.SQL_COMMAND_CREATE_ARTISTS_TABLE);
          }
          if (oldVersion < 5) {
            await db.execute(SqlUtils.SQL_COMMAND_CREATE_PLAYLISTS_TABLE);
            await db.execute(SqlUtils.SQL_COMMAND_CREATE_PLAYLIST_TRACKS_TABLE);
          }
          if (oldVersion < 6) {
            await db.execute(
              'ALTER TABLE trackMetadata ADD COLUMN playCount INTEGER NOT NULL DEFAULT 0',
            );
          }
          if (oldVersion < 7) await migrateLibraryDates(db);
          if (oldVersion < 9) await db.execute(_artTable);
          if (oldVersion >= 5 && oldVersion < 10) {
            await db.execute('ALTER TABLE playlists ADD COLUMN image BLOB');
          }
          if (oldVersion < 8) await fillMissingAddedDates(db);
          if (oldVersion < 11) await migrateTrackNumbers(db);
          if (oldVersion < 12) await migratePersonalization(db);
          if (oldVersion < 14) await migratePlayEvents(db);
        },
      ),
    );
  }

  Future<void> migrateTrackNumbers(Database db) async {
    await db.execute(
      'ALTER TABLE trackMetadata ADD COLUMN trackNumber INTEGER',
    );
    await db.execute('ALTER TABLE trackMetadata ADD COLUMN discNumber INTEGER');
    // Re-read existing files once to populate the new tags.
    await db.execute('UPDATE tracks SET modifiedAt = NULL');
  }

  Future<void> migrateLibraryDates(Database db) async {
    // Earlier versions never recorded import dates.
    await db.execute('ALTER TABLE tracks ADD COLUMN addedAt INTEGER');
    await db.execute(
      'ALTER TABLE tracks ADD COLUMN inLibrary INTEGER NOT NULL DEFAULT 1',
    );
  }

  Future<void> fillMissingAddedDates(Database db) async {
    await db.update('tracks', {
      'addedAt': DateTime.now().millisecondsSinceEpoch,
    }, where: 'addedAt IS NULL');
  }

  static const _artTable =
      'CREATE TABLE IF NOT EXISTS trackArtwork(path TEXT PRIMARY KEY, image BLOB NOT NULL)';
  Future<Set<String>> artworkPaths() async => (await (await database).query(
    'trackArtwork',
    columns: ['path'],
  )).map((r) => r['path'] as String).toSet();
  Future<Uint8List?> artwork(String path) async =>
      _readImage(await database, 'trackArtwork', path);
  Future<void> saveArtwork(String path, Uint8List image) async {
    await (await database).insert('trackArtwork', {
      'path': path,
      'image': image,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> forgetFile(String path) async {
    final batch = (await database).batch();
    batch.update(
      'tracks',
      {'inLibrary': 0},
      where: 'path = ?',
      whereArgs: [path],
    );
    batch.delete('playlist_tracks', where: 'trackPath = ?', whereArgs: [path]);
    batch.delete('trackArtwork', where: 'path = ?', whereArgs: [path]);
    await batch.commit(noResult: true);
  }

  Future<void> markRemoved(Iterable<String> paths) async {
    if (paths.isEmpty) return;
    final batch = (await database).batch();
    for (final path in paths) {
      batch.update(
        'tracks',
        {'inLibrary': 0},
        where: 'path = ?',
        whereArgs: [path],
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> dropTables(Database database) async {
    final db = database;
    await db.execute('DROP TABLE IF EXISTS playEvents');
    await db.execute('DROP TABLE IF EXISTS deletedAudio');
    await db.execute('DROP TABLE IF EXISTS trackArtwork');
    await db.execute(SqlUtils.SQL_COMMAND_DROP_TRACKS_TABLE);
    await db.execute(SqlUtils.SQL_COMMAND_DROP_ARTISTS_TABLE);
    await db.execute(SqlUtils.SQL_COMMAND_DROP_ALBUMS_TABLE);
    await db.execute(SqlUtils.SQL_COMMAND_DROP_TRACK_METADATA_TABLE);
    await db.execute(SqlUtils.SQL_COMMAND_DROP_MUSIC_DIRECTORIES_TABLE);
    await db.execute(SqlUtils.SQL_COMMAND_DROP_PLAYLIST_TRACKS_TABLE);
    await db.execute(SqlUtils.SQL_COMMAND_DROP_PLAYLISTS_TABLE);
    await db.execute('DROP TABLE IF EXISTS listeningDays');
  }

  Future<void> createTables(Database database, int version) async {
    final db = database;
    await db.execute(_artTable);
    await db.execute(SqlUtils.SQL_COMMAND_CREATE_TRACKS_TABLE);
    await db.execute(SqlUtils.SQL_COMMAND_CREATE_ARTISTS_TABLE);
    await db.execute(SqlUtils.SQL_COMMAND_CREATE_ALBUMS_TABLE);
    await db.execute(SqlUtils.SQL_COMMAND_CREATE_TRACK_METADATA_TABLE);
    await db.execute(SqlUtils.SQL_COMMAND_CREATE_MUSIC_DIRECTORIES_TABLE);
    await db.execute(SqlUtils.SQL_COMMAND_CREATE_PLAYLISTS_TABLE);
    await db.execute(SqlUtils.SQL_COMMAND_CREATE_PLAYLIST_TRACKS_TABLE);
    await migratePersonalization(db);
    await migratePlayEvents(db);
  }

  Future<void> migratePlayEvents(Database db) async {
    await db.execute(
      'CREATE TABLE IF NOT EXISTS deletedAudio(hash TEXT PRIMARY KEY, size INTEGER NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE playEvents(id TEXT PRIMARY KEY, path TEXT NOT NULL, day TEXT NOT NULL)',
    );
    await db.execute('CREATE INDEX playEvents_path ON playEvents(path,day)');
    // Retry failed imports and invalid year values from the old ID3 reader.
    await db.execute(
      'UPDATE tracks SET modifiedAt=NULL WHERE id IN (SELECT trackId FROM trackMetadata WHERE durationMicros=0 OR year NOT BETWEEN 1000 AND 9999)',
    );
  }

  Future<List<Map<String, Object?>>> playEvents() async =>
      (await database).query('playEvents');

  Future<void> migratePersonalization(Database db) async {
    await db.execute('ALTER TABLE playlists ADD COLUMN smartRule TEXT');
    await db.execute(
      'CREATE TABLE listeningDays(day TEXT PRIMARY KEY, millis INTEGER NOT NULL DEFAULT 0, plays INTEGER NOT NULL DEFAULT 0)',
    );
  }

  Future<int> saveSmartPlaylist(String name, String rule, int? id) async {
    final db = await database;
    final values = {'name': name, 'smartRule': rule};
    if (id == null) return db.insert('playlists', values);
    final changed = await db.update(
      'playlists',
      values,
      where: 'id=? AND smartRule IS NOT NULL',
      whereArgs: [id],
    );
    if (changed != 1) throw StateError('Missing smart playlist');
    return id;
  }

  static String dayKey(DateTime local) =>
      local.toIso8601String().substring(0, 10);
  static Future<void> _addDay(
    DatabaseExecutor txn,
    String day,
    int millis,
    int plays,
  ) async {
    await txn.insert('listeningDays', {
      'day': day,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
    await txn.rawUpdate(
      'UPDATE listeningDays SET millis=millis+?,plays=plays+? WHERE day=?',
      [millis, plays, day],
    );
  }

  Future<void> addListeningTime(String day, int millis) async {
    await (await database).transaction((txn) => _addDay(txn, day, millis, 0));
  }

  Future<List<Map<String, Object?>>> listeningDays() async =>
      (await database).query('listeningDays', orderBy: 'day DESC');

  Future<List<Map<String, Object?>>> getPlaylists() async {
    final db = await database;
    final rows = await db.rawQuery(
      'SELECT id, name, smartRule, image IS NOT NULL AS hasImage FROM playlists ORDER BY id',
    );
    return [
      for (final row in rows)
        {
          ...row,
          if (row['hasImage'] == 1)
            'image': await _readImage(db, 'playlists', row['id'] as int),
        },
    ];
  }

  Future<void> savePlaylistArtwork(int id, Uint8List image) async {
    await (await database).update(
      'playlists',
      {'image': image},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<String>> getPlaylistTrackPaths(int id) async {
    final rows = await (await database).query(
      'playlist_tracks',
      columns: ['trackPath'],
      where: 'playlistId = ?',
      whereArgs: [id],
      orderBy: 'position',
    );
    return rows.map((row) => row['trackPath'] as String).toList();
  }

  Future<int> createPlaylist(String name) async =>
      (await database).insert('playlists', {'name': name});
  Future<void> renamePlaylist(int id, String name) async => (await database)
      .update('playlists', {'name': name}, where: 'id = ?', whereArgs: [id]);
  Future<void> deletePlaylist(int id) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete(
        'playlist_tracks',
        where: 'playlistId = ?',
        whereArgs: [id],
      );
      await txn.delete('playlists', where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<void> setPlaylistTrackPaths(int id, List<String> paths) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete(
        'playlist_tracks',
        where: 'playlistId = ?',
        whereArgs: [id],
      );
      for (var i = 0; i < paths.length; i++) {
        await txn.insert('playlist_tracks', {
          'playlistId': id,
          'trackPath': paths[i],
          'position': i,
        });
      }
    });
  }

  Future<int> incrementTrackPlayCount(String path) async {
    final db = await database;
    return db.transaction((txn) async {
      final trackRows = await txn.query(
        SqlUtils.SQL_TABLE_TRACKS,
        columns: ['id'],
        where: 'path = ?',
        whereArgs: [path],
        limit: 1,
      );
      if (trackRows.isEmpty) return 0;
      final trackId = trackRows.first['id'] as int;
      final day = dayKey(DateTime.now());
      await _addDay(txn, day, 0, 1);
      await txn.rawInsert(
        'INSERT INTO playEvents(id,path,day) VALUES(lower(hex(randomblob(16))),?,?)',
        [path, day],
      );
      await txn.insert('trackMetadata', {
        'trackId': trackId,
        'playCount': 0,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
      await txn.rawUpdate(
        'UPDATE trackMetadata SET playCount = COALESCE(playCount, 0) + 1 WHERE trackId = ?',
        [trackId],
      );
      final rows = await txn.query(
        'trackMetadata',
        columns: ['playCount'],
        where: 'trackId = ?',
        whereArgs: [trackId],
        limit: 1,
      );
      return (rows.first['playCount'] as num).toInt();
    });
  }

  // -------------------- QUERIES --------------------

  Future<List<TrackDto>> getAllTracks() async {
    final db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      SqlUtils.SQL_TABLE_TRACKS,
    );

    return List.generate(maps.length, (index) {
      return TrackDto(
        id: maps[index]['id'],
        path: maps[index]['path'],
        addedAt: maps[index]['addedAt'] as int?,
        modifiedAt: maps[index]['modifiedAt'] as int?,
      );
    });
  }

  Future<List<Map<String, Object?>>> getCachedTracks({
    int afterId = 0,
    int limit = 256,
  }) async {
    final db = await database;
    return db.rawQuery(
      '''
      SELECT tracks.*,
             trackMetadata.title, trackMetadata.artistName,
             trackMetadata.albumName, trackMetadata.year,
             trackMetadata.trackNumber, trackMetadata.discNumber,
             trackMetadata.durationMicros, trackMetadata.genres,
             trackMetadata.playCount
      FROM tracks
      LEFT JOIN trackMetadata ON trackMetadata.trackId = tracks.id
      WHERE tracks.id > ?
      ORDER BY tracks.id LIMIT ?
    ''',
      [afterId, limit],
    );
  }

  // One cover can exceed Android's CursorWindow even with LIMIT 1.
  Future<Uint8List?> _readImage(
    DatabaseExecutor db,
    String table,
    Object name,
  ) async {
    final column = switch (table) {
      'trackArtwork' => 'path',
      'playlists' => 'id',
      _ => 'name',
    };
    const size = 256 * 1024;
    final bytes = BytesBuilder(copy: false);
    while (true) {
      final rows = await db.rawQuery(
        'SELECT substr(image, ?, ?) AS part FROM $table WHERE $column = ?',
        [bytes.length + 1, size, name],
      );
      if (rows.isEmpty || rows.first['part'] == null) return null;
      final part = rows.first['part'] as Uint8List;
      bytes.add(part);
      if (part.length < size) return bytes.takeBytes();
    }
  }

  Future<Map<String, Uint8List?>> _readImages(String table) async {
    final db = await database;
    final rows = await db.query(table, columns: ['name']);
    final images = <String, Uint8List?>{};
    for (final row in rows) {
      final name = row['name'] as String;
      images[name] = await _readImage(db, table, name);
    }
    return images;
  }

  Future<Map<String, Uint8List?>> getArtistImages() => _readImages('artists');
  Future<Uint8List?> artistImage(String name) async =>
      _readImage(await database, 'artists', name);

  Future<Map<String, String>> picturedArtists() async => {
    for (final row in await (await database).query(
      'artists',
      columns: ['name'],
      where: 'image IS NOT NULL',
    ))
      (row['name'] as String).trim().toLowerCase(): row['name'] as String,
  };

  Future<void> addMissingArtistImage(String name, Uint8List image) async {
    await (await database).transaction((txn) async {
      await txn.rawInsert('INSERT OR IGNORE INTO artists(name) VALUES (?)', [
        name,
      ]);
      await txn.update(
        'artists',
        {'image': image},
        where: 'name=? AND image IS NULL',
        whereArgs: [name],
      );
    });
  }

  Future<void> cacheArtistImage(String name, Uint8List image) async {
    final db = await database;
    await db.insert('artists', {
      'name': name,
      'image': image,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<Map<String, Uint8List?>> getAlbumImages() => _readImages('albums');

  Future<Uint8List?> getAlbumImage(String name) async {
    final db = await database;
    final rows = await db.rawQuery(
      'SELECT name FROM albums WHERE name = ? COLLATE NOCASE ORDER BY name = ? DESC LIMIT 1',
      [name, name],
    );
    if (rows.isEmpty) return null;
    return _readImage(db, 'albums', rows.first['name'] as String);
  }

  Future<void> cacheAlbumImage(String name, Uint8List image) async {
    final db = await database;
    await db.insert('albums', {
      'name': name,
      'image': image,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<bool> updateAlbumInfo({
    required String oldName,
    required String newName,
    Uint8List? image,
  }) async {
    try {
      final db = await database;
      await db.transaction((txn) async {
        final albumRows = await txn.query(
          SqlUtils.SQL_TABLE_ALBUMS,
          columns: ['name'],
        );
        final oldRows = albumRows
            .where(
              (row) =>
                  (row['name'] as String).toLowerCase() ==
                  oldName.toLowerCase(),
            )
            .toList();
        final duplicate = albumRows.any((row) {
          final name = row['name'] as String;
          return name.toLowerCase() == newName.toLowerCase() &&
              name.toLowerCase() != oldName.toLowerCase();
        });
        if (duplicate) {
          throw StateError('An album with that name already exists.');
        }

        Uint8List? previousImage;
        for (final row in oldRows) {
          previousImage ??=
              image ?? await _readImage(txn, 'albums', row['name'] as String);
          await txn.delete(
            SqlUtils.SQL_TABLE_ALBUMS,
            where: 'name = ?',
            whereArgs: [row['name']],
          );
        }

        final metadataRows = await txn.query(
          'trackMetadata',
          columns: ['albumName'],
        );
        final previousNames = metadataRows
            .map((row) => row['albumName'] as String?)
            .whereType<String>()
            .where((name) => name.toLowerCase() == oldName.toLowerCase())
            .toSet();
        for (final previousName in previousNames) {
          await txn.update(
            'trackMetadata',
            {'albumName': newName},
            where: 'albumName = ?',
            whereArgs: [previousName],
          );
        }
        await txn.insert(SqlUtils.SQL_TABLE_ALBUMS, {
          'name': newName,
          'image': image ?? previousImage,
        }, conflictAlgorithm: ConflictAlgorithm.abort);
      });
      return true;
    } catch (error) {
      debugPrint('Could not update album info: $error');
      return false;
    }
  }

  Future<bool> updateArtistInfo({
    required String oldName,
    required String newName,
    Uint8List? image,
  }) async {
    try {
      final db = await database;
      await db.transaction((txn) async {
        final artistRows = await txn.query(
          SqlUtils.SQL_TABLE_ARTISTS,
          columns: ['name'],
        );
        final oldRows = artistRows
            .where(
              (row) =>
                  (row['name'] as String).toLowerCase() ==
                  oldName.toLowerCase(),
            )
            .toList();
        final duplicate = artistRows.any((row) {
          final name = row['name'] as String;
          return name.toLowerCase() == newName.toLowerCase() &&
              name.toLowerCase() != oldName.toLowerCase();
        });
        if (duplicate) {
          throw StateError('An artist with that name already exists.');
        }

        Uint8List? previousImage;
        for (final row in oldRows) {
          previousImage ??=
              image ?? await _readImage(txn, 'artists', row['name'] as String);
          await txn.delete(
            SqlUtils.SQL_TABLE_ARTISTS,
            where: 'name = ?',
            whereArgs: [row['name']],
          );
        }

        final metadataRows = await txn.query(
          'trackMetadata',
          columns: ['artistName'],
        );
        final previousNames = metadataRows
            .map((row) => row['artistName'] as String?)
            .whereType<String>()
            .where((name) => name.toLowerCase() == oldName.toLowerCase())
            .toSet();
        for (final previousName in previousNames) {
          await txn.update(
            'trackMetadata',
            {'artistName': newName},
            where: 'artistName = ?',
            whereArgs: [previousName],
          );
        }
        await txn.insert(SqlUtils.SQL_TABLE_ARTISTS, {
          'name': newName,
          'image': image ?? previousImage,
        }, conflictAlgorithm: ConflictAlgorithm.abort);
      });
      return true;
    } catch (error) {
      debugPrint('Could not update artist info: $error');
      return false;
    }
  }

  Future<void> repairTrackNames(List<Map<String, Object?>> rows) async {
    final batch = (await database).batch();
    for (final row in rows) {
      batch.insert('artists', {
        'name': row['artistName'],
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
      batch.update(
        'trackMetadata',
        {'title': row['title'], 'artistName': row['artistName']},
        where: 'trackId = ?',
        whereArgs: [row['id']],
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> cacheTrackMetadataBatch(
    List<Map<String, Object?>> tracks,
  ) async {
    if (tracks.isEmpty) return;
    final db = await database;
    final batch = db.batch();
    for (final track in tracks) {
      final path = track['path'] as String;
      final artistName = (track['artist'] as String?)?.trim();
      final albumName = (track['album'] as String?)?.trim();
      batch.insert(SqlUtils.SQL_TABLE_TRACKS, {
        'path': path,
        'modifiedAt': track['modifiedAt'],
        'addedAt': track['addedAt'] ?? DateTime.now().millisecondsSinceEpoch,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
      if (artistName != null && artistName.isNotEmpty) {
        batch.insert(SqlUtils.SQL_TABLE_ARTISTS, {
          'name': artistName,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
      if (albumName != null && albumName.isNotEmpty) {
        batch.insert(SqlUtils.SQL_TABLE_ALBUMS, {
          'name': albumName,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
      batch.update(
        SqlUtils.SQL_TABLE_TRACKS,
        {
          'modifiedAt': track['modifiedAt'],
          'inLibrary': 1,
          if (track['addedAt'] != null) 'addedAt': track['addedAt'],
        },
        where: 'path = ?',
        whereArgs: [path],
      );
      batch.rawInsert(
        '''
        INSERT OR REPLACE INTO trackMetadata
          (trackId, title, artistName, albumName, year, trackNumber, discNumber, durationMicros, genres, playCount)
        SELECT tracks.id, ?, ?, ?, ?, ?, ?, ?, ?, COALESCE(trackMetadata.playCount, 0)
        FROM tracks LEFT JOIN trackMetadata ON trackMetadata.trackId = tracks.id
        WHERE tracks.path = ?
      ''',
        [
          track['title'],
          artistName,
          albumName,
          track['year'],
          track['trackNumber'],
          track['discNumber'],
          track['durationMicros'],
          track['genres'] == null ? null : jsonEncode(track['genres']),
          path,
        ],
      );
    }
    await batch.commit(noResult: true);
  }

  Future<TrackDto?> getTrackDtoFromFilePath(String filePath) async {
    final db = await database;
    final List<Map<String, dynamic>> results = await db.rawQuery(
      'SELECT * FROM tracks WHERE path=?',
      [filePath],
    );
    return results.isNotEmpty ? TrackDto.fromJson(results[0]) : null;
  }

  Future<TrackMetadataDto?> getTrackMetadataDtoByTrackId(int trackId) async {
    final db = await database;
    final List<Map<String, dynamic>> results = await db.rawQuery(
      'SELECT * FROM trackMetadata WHERE trackId=?',
      [trackId],
    );
    return results.isNotEmpty ? TrackMetadataDto.fromJson(results[0]) : null;
  }

  Future<List<MusicDirectoryDto>> getAllMusicDirectories() async {
    final db = await database;
    final List<Map<String, dynamic>> maps = await db.query(
      SqlUtils.SQL_TABLE_MUSIC_DIRECTORIES,
    );

    return List.generate(maps.length, (index) {
      return MusicDirectoryDto(
        id: maps[index]['id'],
        path: maps[index]['path'],
      );
    });
  }

  // ---------------- BATCH INSERTION ----------------

  Future<void> batchInsertTracks(List<TrackDto> tracks) async {
    final db = await database;
    final batch = db.batch();

    for (final TrackDto track in tracks) {
      batch.insert(SqlUtils.SQL_TABLE_TRACKS, {
        ...track.toMap(),
        'addedAt': track.addedAt ?? DateTime.now().millisecondsSinceEpoch,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }

    await batch.commit();
  }

  Future<void> batchInsertArtists(List<ArtistDto> artists) async {
    final db = await database;
    final batch = db.batch();

    for (final ArtistDto artist in artists) {
      batch.insert(
        'artists',
        artist.toMap(),
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }

    await batch.commit();
  }

  Future<void> batchInsertAlbums(List<AlbumDto> albums) async {
    final db = await database;
    final batch = db.batch();

    for (final AlbumDto album in albums) {
      batch.insert(
        'albums',
        album.toMap(),
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }

    await batch.commit();
  }

  Future<void> batchInsertTrackMetadata(
    List<TrackMetadataDto> metadataList,
  ) async {
    final db = await database;
    final batch = db.batch();

    for (final TrackMetadataDto metadata in metadataList) {
      batch.insert(
        'trackMetadata',
        metadata.toMap(),
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }

    await batch.commit();
  }

  // ---------------- TRACK EDITION ----------------

  Future<void> updateTags(String path, List<String> tags) async {
    final count = await (await database).update(
      'tracks',
      {'tags': jsonEncode(tags)},
      where: 'path = ?',
      whereArgs: [path],
    );
    if (count != 1) throw StateError('Missing track for $path');
  }

  Future<void> updateTrackGenres(String path, List<String> genres) async {
    final db = await database;
    final count = await db.update(
      'trackMetadata',
      {'genres': jsonEncode(genres)},
      where: 'trackId = (SELECT id FROM tracks WHERE path = ?)',
      whereArgs: [path],
    );
    if (count != 1) throw StateError('Missing metadata for $path');
  }

  Future<bool> editTrack(Track oldTrack, Track newTrack) async {
    try {
      await (await database).transaction((db) async {
        final rows = await db.query(
          'tracks',
          columns: ['id'],
          where: 'path=?',
          whereArgs: [oldTrack.path],
        );
        if (rows.isEmpty) throw StateError('Track no longer in library');
        if (!listEquals(oldTrack.tags, newTrack.tags)) {
          await db.update(
            'tracks',
            {'tags': jsonEncode(newTrack.tags)},
            where: 'id=?',
            whereArgs: [rows.single['id']],
          );
        }
        await db.insert(SqlUtils.SQL_TABLE_ARTISTS, {
          'name': newTrack.artist.trim(),
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
        final albumName = newTrack.album?.trim();
        if (albumName != null && albumName.isNotEmpty) {
          await db.insert(SqlUtils.SQL_TABLE_ALBUMS, {
            'name': albumName,
          }, conflictAlgorithm: ConflictAlgorithm.ignore);
        }
        debugPrint("Modifying track at: ${oldTrack.path}");
        debugPrint("New title: ${newTrack.title}");
        debugPrint("New artist: ${newTrack.artist}");
        debugPrint("New album: ${newTrack.album}");
        debugPrint("New year: ${newTrack.year?.year}");
        await db.execute(
          """
        INSERT INTO trackMetadata (
          trackId, title, artistName, albumName, year, trackNumber, discNumber, genres
        )
        VALUES (
          ?,
          ?, ?, ?, ?, ?, ?, ?
        )
        ON CONFLICT(trackId) DO UPDATE SET
            title      = excluded.title,
            artistName = excluded.artistName,
            albumName  = excluded.albumName,
            year       = excluded.year,
            trackNumber = excluded.trackNumber,
            discNumber = excluded.discNumber,
            genres     = excluded.genres;
        """,
          [
            rows.single['id'],
            newTrack.title,
            newTrack.artist,
            newTrack.album,
            newTrack.year?.year,
            newTrack.trackNumber,
            newTrack.discNumber,
            newTrack.genres == null ? null : jsonEncode(newTrack.genres),
          ],
        );
      });
      return true;
    } on StateError {
      return false;
    } on Exception {
      debugPrint("Error updating table!");
      return false;
    }
  }
}
