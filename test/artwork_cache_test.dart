import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tunomize/data/services/database_service.dart';

class _TestDatabase extends DatabaseService {
  final _db = databaseFactoryFfi.openDatabase(inMemoryDatabasePath);

  @override
  Future<Database> get database => _db;
}

void main() {
  sqfliteFfiInit();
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
      {...song, 'title': 'Edited', 'modifiedAt': 2},
    ]);
    final row = (await service.getCachedTracks()).single;
    expect(row['playCount'], 7);
    expect(row['title'], 'Edited');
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
    final first = await service.getCachedTracks(limit: 2);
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
