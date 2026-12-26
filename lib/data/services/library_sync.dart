import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import '../../domain/lyrics.dart';
import '../../domain/models/playlist.dart';
import '../../domain/models/track.dart';
import 'database_service.dart';
import 'device_transfer.dart';
import 'library_backup.dart';
import 'lyrics_file.dart';

const _imageLimit = 8 * 1024 * 1024;

/// Only expose opaque IDs for selected songs. Paths never cross devices.
Future<void> shareLibraryData(
  SongIndex index,
  List<Track> tracks,
  List<Playlist> lists,
  DatabaseService db,
  List<Map<String, Object?>> days, {
  required bool full,
  List<Track> queue = const [],
  int? current,
  int positionMs = 0,
  bool shareDeletions = false,
}) async {
  final ids = {for (final e in index.files.entries) e.value.path: e.key};
  final artists = await db.picturedArtists();
  final shared = <Track>[];
  for (final t in tracks) {
    final id = ids[t.path];
    if (id == null) continue;
    shared.add(t.clone()..path = id);
    final artist = artists[t.artist.trim().toLowerCase()];
    if (artist != null) {
      index.data['artist/$id'] = () async =>
          await db.artistImage(artist) ?? Uint8List(0);
    }
    final file = await LyricsFile(t.path).target();
    if (await file.exists() &&
        await FileSystemEntity.type(file.path, followLinks: false) ==
            FileSystemEntityType.file) {
      index.data['lyrics/$id'] = () async =>
          utf8.encode((await LyricsFile.read(file.openRead())).source);
    }
  }
  final playlists = <Playlist>[];
  for (final p in lists) {
    if (p.isSystemPlaylist && !p.isLikedSongs) continue;
    final paths = p.trackPaths
        .map((path) => ids[path])
        .whereType<String>()
        .toList();
    if (!full && (paths.isEmpty || p.rule != null)) continue;
    if (paths.isEmpty && p.rule == null && p.trackPaths.isNotEmpty) continue;
    playlists.add(
      Playlist(
        id: 0,
        name: p.name,
        trackPaths: paths,
        image: p.image,
        rule: p.rule,
      ),
    );
  }
  final bytes = encodeLibrary(shared, playlists, full ? days : [], {
    if (full && shareDeletions)
      'removed': [
        for (final entry in await (await db.database).query('deletedAudio'))
          if (!index.files.containsKey(entry['hash']))
            [entry['hash'], entry['size']],
      ],
    if (current != null &&
        current >= 0 &&
        current < queue.length &&
        ids.containsKey(queue[current].path))
      'queue': {
        'songs': [for (final t in queue) ids[t.path]],
        'index': current,
        'position': positionMs,
      },
    'assets': index.data.keys.toList(),
    'events': [
      for (final event in await db.playEvents())
        if (ids[event['path']] case final String id)
          [event['id'], id, event['day']],
    ],
  });
  index.data['manifest'] = () async => bytes;
}

class LibrarySync {
  LibrarySync(this.plan, this.assets, this.matches);
  final RestorePlan plan;
  final Set<String> assets;
  final Map<String, Track> matches;
  int skipped = 0;
  int images = 0;
  int lyrics = 0;

  factory LibrarySync.read(
    Uint8List bytes,
    Map<String, Track> matches,
    List<Playlist> current,
  ) {
    final plan = RestorePlan.read(
      bytes,
      [],
      current,
      syncPaths: {for (final e in matches.entries) e.key: e.value.path},
    );
    final assets = (plan.settings['assets'] as List).cast<String>().toSet();
    return LibrarySync(plan, assets, matches);
  }

  Future<void> copyAssets(
    DatabaseService db,
    Future<Uint8List> Function(String, int) fetch,
    void Function() check,
  ) async {
    final known = (await db.picturedArtists()).keys.toSet();
    for (final e in matches.entries) {
      check();
      final t = e.value;
      final artist = t.artist.trim();
      final key = artist.toLowerCase();
      final picture = 'artist/${e.key}';
      if (artist.isNotEmpty &&
          assets.contains(picture) &&
          !known.contains(key)) {
        try {
          final bytes = await fetch(picture, _imageLimit);
          check();
          if (bytes.isEmpty) throw const FormatException();
          await db.addMissingArtistImage(artist, bytes);
          known.add(key);
          images++;
        } catch (_) {
          check();
          skipped++;
        }
      }
      final lrc = 'lyrics/${e.key}';
      if (!assets.contains(lrc)) continue;
      try {
        final lyricsFile = LyricsFile(t.path);
        final target = await lyricsFile.target();
        if (await target.exists()) continue;
        final doc = LyricsDocument(
          utf8.decode(await fetch(lrc, LyricsDocument.limit)),
        );
        check();
        await LyricsFile.write(
          Platform.isAndroid ? await lyricsFile.privateCopy() : target,
          doc,
          replace: false,
        );
        lyrics++;
      } catch (_) {
        check();
        skipped++;
      }
    }
  }
}
