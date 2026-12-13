import 'dart:io';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:tunomize/data/services/database_service.dart';
import 'package:tunomize/data/services/file_service.dart';
import 'package:tunomize/domain/models/track.dart';

class TracksRepository {
  /// CONSTRUCTOR.
  TracksRepository({
    required FileService fileService,
    required DatabaseService databaseService,
  }) {
    _fileService = fileService;
    _databaseService = databaseService;
    _tracks = [];
    _isInit = ValueNotifier<bool>(false);

    initializeTracks().catchError((Object error, StackTrace stackTrace) {
      debugPrint('Could not initialize music library: $error');
    }).whenComplete(() {
      _isInit.value = true;
    });
  }

  late final FileService _fileService;
  late final DatabaseService _databaseService;

  late final List<Track> _tracks;
  late ValueNotifier<bool> _isInit;

  List<Track> get tracks => _tracks;
  ValueNotifier<bool> get isInit => _isInit;

  /// Calls [FileService] to fetch all files in given directory.
  Future<void> initializeTracks() async {
    const directories = [r"C:\Users\Tommy\Music", r"C:\Users\Tommy\Downloads"];
    final cachedRows = await _databaseService.getCachedTracks();
    final cachedByPath = <String, Map<String, Object?>>{};

    for (final row in cachedRows) {
      final path = row['path'] as String;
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
          _tracks[existingIndex] = track;
        }
      }
      await _databaseService.cacheTrackMetadataBatch(records);
      _isInit.value = false;
      _isInit.value = true;
    }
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
  );

  bool editTrackTitle(Track track, String newTitle) {
    bool res = _fileService.editTrackTitle(track.path, newTitle);
    if (res) track.title = newTitle;
    return res;
  }

  Future<bool> editTrackMetadata(Track oldTrack, Track newTrack) async {
    String trackPath = oldTrack.path;
    print("Old track title: ${oldTrack.title}");
    String? trackTitle = oldTrack.title == newTrack.title
        ? null
        : newTrack.title;
    String? trackArtist = oldTrack.artist == newTrack.artist
        ? null
        : newTrack.artist;
    bool fileRes = _fileService.editTrackMetadata(
      trackPath,
      trackTitle,
      trackArtist,
    );
    bool dbRes = await _databaseService.editTrack(oldTrack, newTrack);

    return fileRes && dbRes;
  }
}
