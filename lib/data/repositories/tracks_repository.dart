import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:tunomize/data/services/batch_tags.dart';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:tunomize/data/services/database_service.dart';
import 'package:tunomize/data/services/file_service.dart';
import 'package:tunomize/data/services/storage_service.dart';
import 'package:tunomize/domain/models/track.dart';

class TracksRepository {
  /// CONSTRUCTOR.
  TracksRepository({
    required FileService fileService,
    required DatabaseService databaseService,
    required StorageService storageService,
  }) {
    _fileService = fileService;
    _databaseService = databaseService;
    _storageService = storageService;
    _tracks = [];
    _isInit = ValueNotifier<bool>(false);

    _initialized = initializeTracks()
        .catchError((Object error, StackTrace stackTrace) {
          debugPrint('Could not initialize music library: $error');
        })
        .whenComplete(() {
          _isInit.value = true;
        });
  }

  late final FileService _fileService;
  late final DatabaseService _databaseService;
  late final StorageService _storageService;

  late final List<Track> _tracks;
  late ValueNotifier<bool> _isInit;
  final ValueNotifier<int> _playCountRevision = ValueNotifier(0);
  late final Future<void> _initialized;

  void resetCounts() {
    for (final t in _tracks) {
      t.playCount = 0;
    }
    _playCountRevision.value++;
  }

  List<Track> get tracks => _tracks;
  ValueNotifier<bool> get isInit => _isInit;
  ValueListenable<int> get playCountRevision => _playCountRevision;
  Future<void> get initialized => _initialized;
  final addedTimes = ValueNotifier<Map<String, DateTime>>(const {});
  final audioAccessDenied = ValueNotifier(false);

  /// Calls [FileService] to fetch all files in given directory.
  Future<void> initializeTracks() async {
    final directories = await _storageService.loadMusicDirectories();
    if (Platform.isAndroid && directories.isNotEmpty) {
      final android = await DeviceInfoPlugin().androidInfo;
      final permission = android.version.sdkInt >= 33
          ? Permission.audio
          : Permission.storage;
      audioAccessDenied.value =
          !await permission.isGranted &&
          !(await permission.request()).isGranted;
      if (audioAccessDenied.value) {
        _isInit.value = true;
        return;
      }
    }
    _artPaths = await _databaseService.artworkPaths();
    final indices = <String, int>{};
    final modified = <String, int?>{};
    final removed = <String>{};
    final inactiveCounts = <String, int>{};
    var cursor = 0;
    final inactiveTags = <String, List<String>>{};
    while (true) {
      final rows = await _databaseService.getCachedTracks(afterId: cursor);
      if (rows.isEmpty) break;
      cursor = rows.last['id'] as int;
      final visible = <Map<String, Object?>>[];
      for (final row in rows) {
        final path = row['path'] as String;
        if (row['inLibrary'] == 0) {
          if (row['tags'] != null) inactiveTags[path] = _readTags(row);
          inactiveCounts[path] = row['playCount'] as int? ?? 0;
        } else if (directories.any((dir) => _isWithinDirectory(path, dir))) {
          visible.add(row);
        } else {
          removed.add(path);
        }
      }
      final repairs = <Map<String, Object?>>[];
      final indexed = await _missingNames(visible, 'artistName');
      for (final row in visible) {
        final path = row['path'] as String;
        final names = resolveTrackNames(
          path,
          row['title'] as String?,
          row['artistName'] as String?,
          indexed[path],
        );
        if (row['title'] != null &&
            (names.title != row['title'] ||
                names.artist != row['artistName'])) {
          repairs.add({
            'id': row['id'],
            'title': names.title,
            'artistName': names.artist,
          });
        }
        indices[path] = _tracks.length;
        if (row['title'] != null) modified[path] = row['modifiedAt'] as int?;
        _tracks.add(
          _trackFromCache({
            ...row,
            'title': names.title,
            'artistName': names.artist,
          }),
        );
      }
      if (visible.isNotEmpty) _publishBatch();
      if (repairs.isNotEmpty) await _databaseService.repairTrackNames(repairs);
    }
    _isInit.value = true;

    final batch = <({String path, int modifiedAt})>[];
    Future<void> flush() async {
      final metadata = await _fileService.loadTrackMetadataBatch(
        batch.map((file) => file.path).toList(),
      );
      final indexed = await _missingNames(metadata, 'artist');
      final records = <Map<String, Object?>>[];
      for (var index = 0; index < metadata.length; index++) {
        final item = metadata[index];
        final file = batch[index];
        final names = resolveTrackNames(
          file.path,
          item['title'] as String?,
          item['artist'] as String?,
          indexed[file.path],
        );
        item['title'] = names.title;
        item['artist'] = names.artist;
        item['modifiedAt'] = file.modifiedAt;
        final existingIndex = indices[file.path];
        if (existingIndex == null) {
          item['addedAt'] = DateTime.now().millisecondsSinceEpoch;
          item['playCount'] = inactiveCounts[file.path] ?? 0;
        } else {
          item['addedAt'] =
              _tracks[existingIndex].addedAt.millisecondsSinceEpoch;
        }
        records.add(item);

        final track = _trackFromMetadata(item);
        track.tags = existingIndex == null
            ? inactiveTags[file.path] ?? const []
            : _tracks[existingIndex].tags;
        if (existingIndex == null) {
          indices[track.path] = _tracks.length;
          _tracks.add(track);
        } else {
          track.playCount = _tracks[existingIndex].playCount;
          _tracks[existingIndex] = track;
        }
      }
      await _databaseService.cacheTrackMetadataBatch(records);
      batch.clear();
      _publishBatch();
    }

    final seen = <String>{};
    var complete = true;
    for (final directory in directories) {
      await for (final file in _fileService.scanAudioFiles(
        directory,
        onIncomplete: () => complete = false,
      )) {
        if (seen.contains(file.path)) continue;
        final stat = await file.stat();
        if (stat.type != FileSystemEntityType.file) continue;
        seen.add(file.path);
        final timestamp = stat.modified.millisecondsSinceEpoch;
        if (modified[file.path] == timestamp) continue;
        batch.add((path: file.path, modifiedAt: timestamp));
        if (batch.length == 32) await flush();
      }
    }
    if (batch.isNotEmpty) await flush();
    if (complete) {
      removed.addAll(indices.keys.where((path) => !seen.contains(path)));
      if (removed.isNotEmpty) {
        _tracks.removeWhere((track) => removed.contains(track.path));
        _publishBatch();
      }
    }
    await _databaseService.markRemoved(removed);
    addedTimes.value = {for (final track in _tracks) track.path: track.addedAt};
  }

  Future<Map<String, List<dynamic>>> _missingNames(
    List<Map<String, Object?>> rows,
    String artistKey,
  ) => _fileService.indexedNames([
    for (final row in rows)
      if ((row['title'] as String?)?.trim().isNotEmpty != true ||
          missingArtist(row[artistKey] as String?))
        row['path'] as String,
  ]);

  void _publishBatch() {
    _isInit.value = false;
    _isInit.value = true;
  }

  Future<void> refreshMusicDirectories() async {
    await initialized;
    _tracks.clear();
    addedTimes.value = const {};
    _isInit.value = false;
    await initializeTracks();
  }

  void mergePlayCounts(Map<String, int> counts) {
    for (final song in _tracks) {
      final count = counts[song.path] ?? 0;
      if (count > song.playCount) song.playCount = count;
    }
    _playCountRevision.value++;
  }

  Future<void> recordTrackPlayed(Track track) async {
    final count = await _databaseService.incrementTrackPlayCount(track.path);
    track.playCount = count;
    final index = _tracks.indexWhere((item) => item.path == track.path);
    if (index >= 0) _tracks[index].playCount = count;
    _playCountRevision.value++;
  }

  bool _isWithinDirectory(String path, String directory) {
    final normalizedPath = path.replaceAll('\\', '/').toLowerCase();
    final normalizedDirectory = directory
        .replaceAll('\\', '/')
        .toLowerCase()
        .replaceAll(RegExp(r'/+$'), '');
    return normalizedPath.startsWith('$normalizedDirectory/');
  }

  Track _trackFromCache(Map<String, Object?> row) => Track(
    artworkRevision: _artPaths.contains(row['path']) ? 1 : 0,
    addedAt: _addedAt(row),
    title: row['title'] as String? ?? '',
    duration: Duration(
      microseconds: (row['durationMicros'] as num?)?.toInt() ?? 0,
    ),
    artist: row['artistName'] as String? ?? 'Unknown Artist',
    path: row['path'] as String,
    album: row['albumName'] as String?,
    trackNumber: row['trackNumber'] as int?,
    discNumber: row['discNumber'] as int?,
    year: row['year'] == null ? null : DateTime((row['year'] as num).toInt()),
    tags: _readTags(row),
    genres: row['genres'] == null
        ? null
        : (jsonDecode(row['genres'] as String) as List).cast<String>(),
    playCount: (row['playCount'] as num?)?.toInt() ?? 0,
  );

  DateTime? _addedAt(Map<String, Object?> row) {
    final value = row['addedAt'] as int?;
    return value == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(value, isUtc: true);
  }

  List<String> _readTags(Map<String, Object?> row) => row['tags'] == null
      ? const []
      : (jsonDecode(row['tags'] as String) as List).cast<String>();

  Track _trackFromMetadata(Map<String, Object?> metadata) => Track(
    artworkRevision: _artPaths.contains(metadata['path']) ? 1 : 0,
    addedAt: _addedAt(metadata),
    title: metadata['title'] as String? ?? '',
    duration: Duration(microseconds: metadata['durationMicros'] as int? ?? 0),
    artist: metadata['artist'] as String? ?? 'Unknown Artist',
    path: metadata['path'] as String,
    album: metadata['album'] as String?,
    trackNumber: metadata['trackNumber'] as int?,
    discNumber: metadata['discNumber'] as int?,
    year: metadata['year'] == null
        ? null
        : DateTime((metadata['year'] as num).toInt()),
    genres: (metadata['genres'] as List?)?.cast<String>(),
    playCount: (metadata['playCount'] as num?)?.toInt() ?? 0,
  );

  Set<String> _artPaths = {};
  Future<Uint8List?> embeddedArtwork(String path) =>
      _fileService.loadEmbeddedAlbumCover(path);

  Future<Uint8List?> artwork(String path) => _databaseService.artwork(path);
  Future<bool> writeFrontCover(String path, Uint8List bytes) =>
      _fileService.saveFrontCover(path, bytes);
  Future<void> saveArtwork(Track track, Uint8List bytes) async {
    await _databaseService.saveArtwork(track.path, bytes);
    _artPaths.add(track.path);
    track.artworkRevision++;
    for (final item in _tracks.where((t) => t.path == track.path)) {
      item.artworkRevision = track.artworkRevision;
    }
    _publishBatch();
  }

  Future<bool> deleteFile(String path) async {
    await initialized;
    if (!_tracks.any((t) => t.path == path)) {
      throw StateError('Track no longer in library');
    }
    String? hash;
    int? size;
    if (path.toLowerCase().endsWith('.mp3')) {
      try {
        final file = File(path);
        size = await file.length();
        hash = (await sha256.bind(file.openRead()).first).toString();
      } on FileSystemException {
        // Android may grant delete access without read access.
      }
    }
    if (!await _fileService.deleteAudio(path)) return false;
    _tracks.removeWhere((t) => t.path == path);
    _artPaths.remove(path);
    addedTimes.value = {...addedTimes.value}..remove(path);
    _publishBatch();
    await _databaseService.forgetFile(path);
    if (hash != null) {
      await (await _databaseService.database).rawInsert(
        'INSERT OR REPLACE INTO deletedAudio(hash,size) VALUES(?,?)',
        [hash, size],
      );
    }
    return true;
  }

  bool editTrackTitle(Track track, String newTitle) {
    bool res = _fileService.editTrackTitle(track.path, newTitle);
    if (res) track.title = newTitle;
    return res;
  }

  Future<int> deleteTag(String name) async {
    await initialized;
    final key = name.trim().toLowerCase();
    var failures = 0;
    for (final song in [..._tracks]) {
      final remaining = song.tags.where((s) => s.toLowerCase() != key).toList();
      if (remaining.length == song.tags.length) continue;
      try {
        await _databaseService.updateTags(song.path, remaining);
        song.tags = remaining;
      } catch (e) {
        debugPrint('Could not remove tag: $e');
        failures++;
      }
    }
    _publishBatch();
    return failures;
  }

  Future<bool> editTags(Track song, List<String> tags) async {
    await _databaseService.updateTags(song.path, tags);
    song.tags = tags.toList();
    _publishBatch();
    return true;
  }

  Future<Map<Track, String>> deleteGenre(String name) async {
    await initialized;
    final key = name.trim().toLowerCase();
    final failed = <Track, String>{};
    if (key.isEmpty) return failed;
    final blocked = <Track>[];
    Future<void> update(Track track, {bool retry = false}) async {
      final before = track.genres;
      if (before == null) return;
      final after = before
          .where((tag) => tag.trim().toLowerCase() != key)
          .toList();
      if (after.length == before.length) return;
      try {
        await _fileService.replaceGenres(track.path, before, after);
      } on GenreConflict {
        failed[track] = 'Tags changed. Rescan your library.';
        return;
      } on FileSystemException catch (e) {
        if ({1, 13}.contains(e.osError?.errorCode)) {
          if (!retry) {
            blocked.add(track);
          } else {
            failed[track] = 'Write access still blocked.';
          }
        } else {
          failed[track] = e.osError?.message ?? 'File unavailable.';
        }
        return;
      } catch (e) {
        debugPrint('Could not update genres for ${track.path}: $e');
        failed[track] = 'Could not edit MP3 tags.';
        return;
      }
      try {
        await _databaseService.updateTrackGenres(track.path, after);
        track.genres = after;
      } catch (e) {
        debugPrint('Could not save genres: $e');
        failed[track] = 'Library update failed.';
        try {
          await _fileService.replaceGenres(track.path, after, before);
        } catch (e) {
          failed[track] = 'File and library may differ. Rescan your library.';
        }
      }
    }

    for (final track in [..._tracks]) {
      await update(track);
    }
    if (blocked.isNotEmpty) {
      final size =
          Platform.isAndroid &&
              (await DeviceInfoPlugin().androidInfo).version.sdkInt < 30
          ? 1
          : 500;
      for (var i = 0; i < blocked.length; i += size) {
        final batch = blocked.skip(i).take(size).toList();
        try {
          if (!await _fileService.requestGenreWrites(
            batch.map((t) => t.path).toList(),
          )) {
            for (final track in blocked.skip(i)) {
              failed[track] = 'Write access not granted.';
            }
            break;
          }
        } catch (e) {
          debugPrint('Could not request write access: $e');
          for (final track in batch) {
            failed[track] = 'Could not request write access.';
          }
          continue;
        }
        for (final track in batch) {
          await update(track, retry: true);
        }
      }
    }
    _publishBatch();
    return failed;
  }

  Future<Map<String, String>> batchEdit(
    List<Track> songs,
    TagChanges changes,
    ValueChanged<int> progress,
  ) async {
    await initialized;
    final failures = <String, String>{};
    final active = _tracks.toSet();
    for (final (index, song) in songs.indexed) {
      try {
        if (!active.contains(song)) {
          throw StateError('Song is no longer in this library');
        }
        await saveBatchTags(_databaseService, song, changes);
      } catch (e) {
        failures[song.path] = e.toString();
      }
      progress(index + 1);
    }
    _publishBatch();
    return failures;
  }

  Future<bool> editTrackMetadata(
    Track oldTrack,
    Track newTrack, {
    Uint8List? artwork,
  }) async {
    final fileSaved = await _fileService.saveTrackMetadata(
      oldTrack.path,
      newTrack,
      artwork: artwork,
    );
    if (!fileSaved) return false;
    return _databaseService.editTrack(oldTrack, newTrack);
  }

  Future<bool> updateArtistName({
    required String oldName,
    required String newName,
    Uint8List? image,
  }) async {
    final affectedTracks = _tracks
        .where(
          (track) => track.artist.trim().toLowerCase() == oldName.toLowerCase(),
        )
        .toList();
    final oldNames = {
      for (final track in affectedTracks) track.path: track.artist,
    };
    final results = await _fileService.editTrackArtists({
      for (final path in oldNames.keys) path: newName,
    });
    final changedPaths = <String>{};
    var resultIndex = 0;
    for (final path in oldNames.keys) {
      if (results[resultIndex]) changedPaths.add(path);
      resultIndex++;
    }
    if (changedPaths.length != affectedTracks.length) {
      await _fileService.editTrackArtists({
        for (final path in changedPaths) path: oldNames[path]!,
      });
      return false;
    }

    final saved = await _databaseService.updateArtistInfo(
      oldName: oldName,
      newName: newName,
      image: image,
    );
    if (!saved) {
      await _fileService.editTrackArtists(oldNames);
      return false;
    }

    for (final track in affectedTracks) {
      track.artist = newName;
    }
    return true;
  }

  Future<bool> updateAlbumName({
    required String oldName,
    required String newName,
    Uint8List? image,
  }) async {
    final affectedTracks = _tracks
        .where(
          (track) => track.album?.trim().toLowerCase() == oldName.toLowerCase(),
        )
        .toList();
    final oldNames = {
      for (final track in affectedTracks) track.path: track.album!,
    };
    final results = await _fileService.editTrackAlbums({
      for (final path in oldNames.keys) path: newName,
    });
    final changedPaths = <String>{};
    var resultIndex = 0;
    for (final path in oldNames.keys) {
      if (results[resultIndex]) changedPaths.add(path);
      resultIndex++;
    }
    if (changedPaths.length != affectedTracks.length) {
      await _fileService.editTrackAlbums({
        for (final path in changedPaths) path: oldNames[path]!,
      });
      return false;
    }

    final saved = await _databaseService.updateAlbumInfo(
      oldName: oldName,
      newName: newName,
      image: image,
    );
    if (!saved) {
      await _fileService.editTrackAlbums(oldNames);
      return false;
    }

    for (final track in affectedTracks) {
      track.album = newName;
    }
    return true;
  }
}
