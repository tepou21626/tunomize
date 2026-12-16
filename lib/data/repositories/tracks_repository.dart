import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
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

    _initialized = initializeTracks().catchError((Object error, StackTrace stackTrace) {
      debugPrint('Could not initialize music library: $error');
    }).whenComplete(() {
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

  List<Track> get tracks => _tracks;
  ValueNotifier<bool> get isInit => _isInit;
  ValueListenable<int> get playCountRevision => _playCountRevision;
  Future<void> get initialized => _initialized;

  /// Calls [FileService] to fetch all files in given directory.
  Future<void> initializeTracks() async {
    final directories = await _storageService.loadMusicDirectories();
    final cachedRows = await _databaseService.getCachedTracks();
    final cachedByPath = <String, Map<String, Object?>>{};

    for (final row in cachedRows) {
      final path = row['path'] as String;
      if (!directories.any((directory) => _isWithinDirectory(path, directory))) {
        continue;
      }
      cachedByPath[path] = row;
      if (row['title'] != null) {
        _tracks.add(_trackFromCache(row));
      }
    }
    _isInit.value = true;

    final files = <FileSystemEntity>[];
    for (final directory in directories) {
      files.addAll(await _fileService.listMp3Files(directory));
    }

    final changedFiles = <({String path, int modifiedAt})>[];
    for (final file in files) {
      final stat = await file.stat();
      if (stat.type != FileSystemEntityType.file) continue;
      final modifiedAt = stat.modified.millisecondsSinceEpoch;
      final cached = cachedByPath[file.path];
      if (cached == null ||
          cached['modifiedAt'] != modifiedAt ||
          cached['title'] == null) {
        changedFiles.add((path: file.path, modifiedAt: modifiedAt));
      }
    }

    const batchSize = 32;
    for (var start = 0; start < changedFiles.length; start += batchSize) {
      final batch = changedFiles.skip(start).take(batchSize).toList();
      final metadata = await _fileService.loadTrackMetadataBatch(
        batch.map((file) => file.path).toList(),
      );
      final records = <Map<String, Object?>>[];
      for (var index = 0; index < metadata.length; index++) {
        final item = metadata[index];
        final file = batch[index];
        item['modifiedAt'] = file.modifiedAt;
        records.add(item);

        final track = _trackFromMetadata(item);
        final existingIndex = _tracks.indexWhere((t) => t.path == track.path);
        if (existingIndex == -1) {
          _tracks.add(track);
        } else {
          track.playCount = _tracks[existingIndex].playCount;
          _tracks[existingIndex] = track;
        }
      }
      await _databaseService.cacheTrackMetadataBatch(records);
      _isInit.value = false;
      _isInit.value = true;
    }
  }

  Future<void> refreshMusicDirectories() async {
    _tracks.clear();
    _isInit.value = false;
    await initializeTracks();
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
    title: row['title'] as String? ?? '',
    duration: Duration(
      microseconds: (row['durationMicros'] as num?)?.toInt() ?? 0,
    ),
    artist: row['artistName'] as String? ?? 'Unknown Artist',
    path: row['path'] as String,
    album: row['albumName'] as String?,
    year: row['year'] == null
        ? null
        : DateTime((row['year'] as num).toInt()),
    genres: row['genres'] == null
        ? null
        : (jsonDecode(row['genres'] as String) as List).cast<String>(),
      playCount: (row['playCount'] as num?)?.toInt() ?? 0,
  );

  Track _trackFromMetadata(Map<String, Object?> metadata) => Track(
    title: metadata['title'] as String? ?? '',
    duration: Duration(
      microseconds: metadata['durationMicros'] as int? ?? 0,
    ),
    artist: metadata['artist'] as String? ?? 'Unknown Artist',
    path: metadata['path'] as String,
    album: metadata['album'] as String?,
    year: metadata['year'] == null
        ? null
        : DateTime((metadata['year'] as num).toInt()),
    genres: (metadata['genres'] as List?)?.cast<String>(),
    playCount: (metadata['playCount'] as num?)?.toInt() ?? 0,
  );

  bool editTrackTitle(Track track, String newTitle) {
    bool res = _fileService.editTrackTitle(track.path, newTitle);
    if (res) track.title = newTitle;
    return res;
  }

  Future<bool> editTrackMetadata(Track oldTrack, Track newTrack) async {
    final fileSaved = _fileService.editTrackMetadata(oldTrack.path, newTrack);
    if (!fileSaved) return false;
    return _databaseService.editTrack(oldTrack, newTrack);
  }

  Future<bool> updateArtistName({
    required String oldName,
    required String newName,
    Uint8List? image,
  }) async {
    final affectedTracks = _tracks
        .where((track) => track.artist.trim().toLowerCase() == oldName.toLowerCase())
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
