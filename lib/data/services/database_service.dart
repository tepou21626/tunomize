import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';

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

  // --------------- GETTERS ----------------

  Future<Database> get database async {
    if (_db != null) {
      return _db!;
    } else {
      _db = await initWinDB();
      return _db!;
    }
  }

  // -------------- ATTRIBUTES --------------

  Database? _db;

  // --------------- METHODS ----------------

  /// Initializes database.
  Future<Database> initWinDB() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;

    final currentDir = Directory.current.path;
    final databasePath = "$currentDir\\tunomize.db";

    // // ✅ In debug mode: wipe DB every time
    // final dbFile = File(databasePath);
    // if (dbFile.existsSync()) {
    //   dbFile.deleteSync();
    //   print("DEBUG: Database wiped at $databasePath");
    // }

    return await databaseFactory.openDatabase(
      databasePath,
      options: OpenDatabaseOptions(
        version: 6,
        onCreate: createTables,
        onUpgrade: (db, oldVersion, newVersion) async {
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
        },
      ),
    );
  }

  Future<void> dropTables(Database database) async {
    final db = database;
    await db.execute(SqlUtils.SQL_COMMAND_DROP_TRACKS_TABLE);
    await db.execute(SqlUtils.SQL_COMMAND_DROP_ARTISTS_TABLE);
    await db.execute(SqlUtils.SQL_COMMAND_DROP_ALBUMS_TABLE);
    await db.execute(SqlUtils.SQL_COMMAND_DROP_TRACK_METADATA_TABLE);
    await db.execute(SqlUtils.SQL_COMMAND_DROP_MUSIC_DIRECTORIES_TABLE);
    await db.execute(SqlUtils.SQL_COMMAND_DROP_PLAYLIST_TRACKS_TABLE);
    await db.execute(SqlUtils.SQL_COMMAND_DROP_PLAYLISTS_TABLE);
  }

  Future<void> createTables(Database database, int version) async {
    final db = database;
    await db.execute(SqlUtils.SQL_COMMAND_CREATE_TRACKS_TABLE);
    await db.execute(SqlUtils.SQL_COMMAND_CREATE_ARTISTS_TABLE);
    await db.execute(SqlUtils.SQL_COMMAND_CREATE_ALBUMS_TABLE);
    await db.execute(SqlUtils.SQL_COMMAND_CREATE_TRACK_METADATA_TABLE);
    await db.execute(SqlUtils.SQL_COMMAND_CREATE_MUSIC_DIRECTORIES_TABLE);
    await db.execute(SqlUtils.SQL_COMMAND_CREATE_PLAYLISTS_TABLE);
    await db.execute(SqlUtils.SQL_COMMAND_CREATE_PLAYLIST_TRACKS_TABLE);
  }

  Future<List<Map<String, Object?>>> getPlaylists() async => (await database).query('playlists', orderBy: 'id');
  Future<List<String>> getPlaylistTrackPaths(int id) async {
    final rows = await (await database).query('playlist_tracks', columns: ['trackPath'], where: 'playlistId = ?', whereArgs: [id], orderBy: 'position');
    return rows.map((row) => row['trackPath'] as String).toList();
  }
  Future<int> createPlaylist(String name) async => (await database).insert('playlists', {'name': name});
  Future<void> renamePlaylist(int id, String name) async => (await database).update('playlists', {'name': name}, where: 'id = ?', whereArgs: [id]);
  Future<void> deletePlaylist(int id) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('playlist_tracks', where: 'playlistId = ?', whereArgs: [id]);
      await txn.delete('playlists', where: 'id = ?', whereArgs: [id]);
    });
  }
  Future<void> setPlaylistTrackPaths(int id, List<String> paths) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('playlist_tracks', where: 'playlistId = ?', whereArgs: [id]);
      for (var i = 0; i < paths.length; i++) {
        await txn.insert('playlist_tracks', {'playlistId': id, 'trackPath': paths[i], 'position': i});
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
      await txn.insert(
        'trackMetadata',
        {'trackId': trackId, 'playCount': 0},
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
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
      SqlUtils.SQL_TABLE_TRACKS
    );

    return List.generate(maps.length, (index) {
      return TrackDto(
        id: maps[index]['id'],
        path: maps[index]['path'],
        modifiedAt: maps[index]['modifiedAt'] as int?,
      );
    });
  }

  Future<List<Map<String, Object?>>> getCachedTracks() async {
    final db = await database;
    return db.rawQuery('''
      SELECT tracks.id, tracks.path, tracks.modifiedAt,
             trackMetadata.title, trackMetadata.artistName,
             trackMetadata.albumName, trackMetadata.year,
             trackMetadata.durationMicros, trackMetadata.genres,
             trackMetadata.playCount
      FROM tracks
      LEFT JOIN trackMetadata ON trackMetadata.trackId = tracks.id
      ORDER BY tracks.id
    ''');
  }

  Future<Map<String, Uint8List?>> getArtistImages() async {
    final db = await database;
    final rows = await db.query('artists', columns: ['name', 'image']);
    return {
      for (final row in rows)
        row['name'] as String: row['image'] as Uint8List?,
    };
  }

  Future<void> cacheArtistImage(String name, Uint8List image) async {
    final db = await database;
    await db.insert(
      'artists',
      {'name': name, 'image': image},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<Map<String, Uint8List?>> getAlbumImages() async {
    final db = await database;
    final rows = await db.query('albums', columns: ['name', 'image']);
    return {
      for (final row in rows)
        row['name'] as String: row['image'] as Uint8List?,
    };
  }

  Future<Uint8List?> getAlbumImage(String name) async {
    final db = await database;
    final exactRows = await db.query(
      SqlUtils.SQL_TABLE_ALBUMS,
      columns: ['image'],
      where: 'name = ?',
      whereArgs: [name],
      limit: 1,
    );
    if (exactRows.isNotEmpty) {
      final image = exactRows.first['image'] as Uint8List?;
      if (image != null) return image;
    }

    final names = await db.query(SqlUtils.SQL_TABLE_ALBUMS, columns: ['name']);
    String? matchingName;
    for (final row in names) {
      final storedName = row['name'] as String;
      if (storedName.toLowerCase() == name.toLowerCase()) {
        matchingName = storedName;
        break;
      }
    }
    if (matchingName == null) return null;
    final rows = await db.query(
      SqlUtils.SQL_TABLE_ALBUMS,
      columns: ['image'],
      where: 'name = ?',
      whereArgs: [matchingName],
      limit: 1,
    );
    if (rows.isNotEmpty) return rows.first['image'] as Uint8List?;
    return null;
  }

  Future<void> cacheAlbumImage(String name, Uint8List image) async {
    final db = await database;
    await db.insert(
      'albums',
      {'name': name, 'image': image},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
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
          columns: ['name', 'image'],
        );
        final oldRows = albumRows
            .where((row) => (row['name'] as String).toLowerCase() == oldName.toLowerCase())
            .toList();
        final duplicate = albumRows.any((row) {
          final name = row['name'] as String;
          return name.toLowerCase() == newName.toLowerCase() &&
              name.toLowerCase() != oldName.toLowerCase();
        });
        if (duplicate) throw StateError('An album with that name already exists.');

        Uint8List? previousImage;
        for (final row in oldRows) {
          previousImage ??= row['image'] as Uint8List?;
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
        await txn.insert(
          SqlUtils.SQL_TABLE_ALBUMS,
          {'name': newName, 'image': image ?? previousImage},
          conflictAlgorithm: ConflictAlgorithm.abort,
        );
      });
      return true;
    } catch (error) {
      print('Could not update album info: $error');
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
          columns: ['name', 'image'],
        );
        final oldRows = artistRows
            .where((row) => (row['name'] as String).toLowerCase() == oldName.toLowerCase())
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
          previousImage ??= row['image'] as Uint8List?;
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
        await txn.insert(
          SqlUtils.SQL_TABLE_ARTISTS,
          {'name': newName, 'image': image ?? previousImage},
          conflictAlgorithm: ConflictAlgorithm.abort,
        );
      });
      return true;
    } catch (error) {
      print('Could not update artist info: $error');
      return false;
    }
  }

  Future<void> cacheTrackMetadataBatch(
    List<Map<String, Object?>> tracks,
  ) async {
    if (tracks.isEmpty) return;
    final db = await database;
    await db.transaction((txn) async {
      for (final track in tracks) {
        final path = track['path'] as String;
        final artistName = (track['artist'] as String?)?.trim();
        final albumName = (track['album'] as String?)?.trim();
        await txn.insert(
          SqlUtils.SQL_TABLE_TRACKS,
          {'path': path, 'modifiedAt': track['modifiedAt']},
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
        if (artistName != null && artistName.isNotEmpty) {
          await txn.insert(
            SqlUtils.SQL_TABLE_ARTISTS,
            {'name': artistName},
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
        if (albumName != null && albumName.isNotEmpty) {
          await txn.insert(
            SqlUtils.SQL_TABLE_ALBUMS,
            {'name': albumName},
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
        await txn.update(
          SqlUtils.SQL_TABLE_TRACKS,
          {'modifiedAt': track['modifiedAt']},
          where: 'path = ?',
          whereArgs: [path],
        );
        final rows = await txn.query(
          SqlUtils.SQL_TABLE_TRACKS,
          columns: ['id'],
          where: 'path = ?',
          whereArgs: [path],
          limit: 1,
        );
        final oldMetadata = await txn.query(
          'trackMetadata',
          columns: ['playCount'],
          where: 'trackId = ?',
          whereArgs: [rows.single['id']],
          limit: 1,
        );
        await txn.insert(
          'trackMetadata',
          {
            'trackId': rows.single['id'],
            'title': track['title'],
            'artistName': track['artist'],
            'albumName': track['album'],
            'year': track['year'],
            'durationMicros': track['durationMicros'],
            'genres': track['genres'] == null
                ? null
                : jsonEncode(track['genres']),
            'playCount': oldMetadata.isEmpty
                ? 0
                : oldMetadata.first['playCount'],
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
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
      return MusicDirectoryDto(id: maps[index]['id'], path: maps[index]['path']);
    });
  }

  // ---------------- BATCH INSERTION ----------------

  Future<void> batchInsertTracks(List<TrackDto> tracks) async {
    final db = await database;
    final batch = db.batch();

    for (final TrackDto track in tracks) {
      batch.insert(
        SqlUtils.SQL_TABLE_TRACKS,
        track.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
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

  Future<bool> editTrack(Track oldTrack, Track newTrack) async {
    try {
      final db = await database;
      await db.insert(
        SqlUtils.SQL_TABLE_ARTISTS,
        {'name': newTrack.artist.trim()},
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
      final albumName = newTrack.album?.trim();
      if (albumName != null && albumName.isNotEmpty) {
        await db.insert(
          SqlUtils.SQL_TABLE_ALBUMS,
          {'name': albumName},
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
      print("Modifying track at: ${oldTrack.path}");
      print("New title: ${newTrack.title}");
      print("New artist: ${newTrack.artist}");
      print("New album: ${newTrack.album}");
      print("New year: ${newTrack.year?.year}");
      await db.execute(
        """
        INSERT INTO trackMetadata (
          trackId, title, artistName, albumName, year, genres
        )
        VALUES (
          (SELECT id FROM tracks WHERE path = ?),
          ?, ?, ?, ?, ?
        )
        ON CONFLICT(trackId) DO UPDATE SET
            title      = excluded.title,
            artistName = excluded.artistName,
            albumName  = excluded.albumName,
            year       = excluded.year,
            genres     = excluded.genres;
        """,
        [
          oldTrack.path,
          newTrack.title,
          newTrack.artist,
          newTrack.album,
          newTrack.year?.year,
          newTrack.genres == null ? null : jsonEncode(newTrack.genres),
        ],
      );
      return true;
    } on Exception {
      print("Error updating table!");
      return false;
    }
  }
}
