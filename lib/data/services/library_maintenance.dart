import 'dart:convert';
import 'dart:io';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tunomize/domain/models/track.dart';

typedef Relink = ({String oldPath, String path});
Future<List<Relink>> movedSongs(Database db, List<Track> songs) async {
  final byName = <(String, int), List<Track>>{};
  String name(String path) => path.split(RegExp(r'[/\\]')).last.toLowerCase();
  for (final t in songs) {
    (byName[(name(t.path), t.duration.inSeconds)] ??= []).add(t);
  }
  final results = <Relink>[];
  for (final row in await db.rawQuery(
    'SELECT path,durationMicros FROM tracks JOIN trackMetadata ON trackId=tracks.id WHERE inLibrary=0 AND durationMicros>0',
  )) {
    final path = row['path'] as String;
    final group =
        byName[(name(path), (row['durationMicros'] as int) ~/ 1000000)];
    if (group?.length == 1 && !await File(path).exists()) {
      results.add((oldPath: path, path: group!.single.path));
    }
  }
  return results;
}

Future<void> relinkSong(Database db, Relink link) async {
  if (await File(link.oldPath).exists() || !await File(link.path).exists()) {
    throw const FileSystemException('Files changed');
  }
  await db.transaction((txn) async {
    final old = (await txn.query(
      'tracks',
      where: 'path=? AND inLibrary=0',
      whereArgs: [link.oldPath],
    )).single;
    final current = (await txn.query(
      'tracks',
      where: 'path=? AND inLibrary=1',
      whereArgs: [link.path],
    )).single;
    final paths = [link.path, link.oldPath];
    await txn.rawUpdate(
      'UPDATE OR IGNORE playlist_tracks SET trackPath=? WHERE trackPath=?',
      paths,
    );
    await txn.delete(
      'playlist_tracks',
      where: 'trackPath=?',
      whereArgs: [link.oldPath],
    );
    await txn.rawUpdate(
      'UPDATE OR IGNORE trackArtwork SET path=? WHERE path=?',
      paths,
    );
    await txn.rawUpdate('UPDATE playEvents SET path=? WHERE path=?', paths);
    await txn.rawUpdate(
      'UPDATE trackMetadata SET playCount=playCount+COALESCE((SELECT playCount FROM trackMetadata WHERE trackId=?),0) WHERE trackId=?',
      [old['id'], current['id']],
    );
    final tags = <String>{};
    for (final row in [current, old]) {
      if (row['tags'] != null) {
        tags.addAll((jsonDecode(row['tags'] as String) as List).cast<String>());
      }
    }
    await txn.update(
      'tracks',
      {
        'tags': jsonEncode(tags.toList()),
        'addedAt': old['addedAt'] ?? current['addedAt'],
      },
      where: 'id=?',
      whereArgs: [current['id']],
    );
    await txn.delete(
      'trackMetadata',
      where: 'trackId=?',
      whereArgs: [old['id']],
    );
    await txn.delete('tracks', where: 'id=?', whereArgs: [old['id']]);
  });
}

String organizedName(Track song, String pattern) {
  String clean(String value) {
    final s = value
        .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1f]'), '_')
        .trim()
        .replaceAll(RegExp(r'[. ]+$'), '');
    if (s.isEmpty) return 'Unknown';
    return RegExp(
          r'^(con|prn|aux|nul|com[0-9]|lpt[0-9])(?:\.|$)',
          caseSensitive: false,
        ).hasMatch(s)
        ? '_$s'
        : s;
  }

  final parts = {
    'artist': song.artist,
    'album': song.album ?? 'Singles',
    'title': song.title,
    'year': song.year?.year.toString() ?? 'Unknown',
    'track': (song.trackNumber ?? 0).toString().padLeft(2, '0'),
  };
  final extension = song.path.split('.').last.toLowerCase();
  if (!const {'mp3', 'flac', 'm4a', 'wav', 'ogg'}.contains(extension)) {
    throw const FormatException();
  }
  final folders = pattern
      .split('/')
      .map(
        (part) => clean(
          part.replaceAllMapped(
            RegExp(r'\{(artist|album|title|year|track)\}'),
            (m) => clean(parts[m[1]]!),
          ),
        ),
      )
      .join(Platform.pathSeparator);
  return '$folders.$extension';
}

Future<int> exportOrganized(
  Directory parent,
  List<Track> songs,
  String pattern,
) async {
  final root = await parent.createTemp('Tunomize-');
  var copied = 0;
  for (final song in songs) {
    final output = File('${root.path}/${organizedName(song, pattern)}');
    try {
      await output.create(recursive: true, exclusive: true);
      try {
        await File(song.path).openRead().pipe(output.openWrite());
        copied++;
      } catch (_) {
        if (await output.exists()) await output.delete();
        rethrow;
      }
    } on FileSystemException {
      continue;
    }
  }
  return copied;
}
