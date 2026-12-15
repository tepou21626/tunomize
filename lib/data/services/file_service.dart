import 'dart:io';
import 'dart:isolate';
import 'package:flutter/foundation.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:audio_metadata_reader/audio_metadata_reader.dart';

class FileService {
  /// Returns all mp3 files under [directoryPath]
  Future<List<FileSystemEntity>> listMp3Files(String directoryPath) async {
    final directory = Directory(directoryPath);

    if (!await directory.exists()) {
      return const [];
    }

    final files = <FileSystemEntity>[];
    await for (final entity in directory.list(
      recursive: true,
      followLinks: false,
    )) {
      if (entity is File && entity.path.toLowerCase().endsWith('.mp3')) {
        files.add(entity);
      }
    }
    return files;
  }

  /// Reads metadata and returns a `Track` data object.
  Track loadTrackDataFromPath(String filePath) {
    File musicFile = File(filePath);
    final metaData = readMetadata(musicFile, getImage: false);

    // Track initialisation - Required fields.
    String trackTitle = metaData.title ?? "";
    Duration trackDuration = metaData.duration ?? Duration();
    String trackArtist = metaData.artist ?? "Unkown Artist";

    // Track initialisation - Optional fields.
    String? trackAlbum = metaData.album;
    DateTime? trackYear = metaData.year;
    List<String>? trackGenres = metaData.genres;

    Track track = Track(
      title: trackTitle,
      path: filePath,
      duration: trackDuration,
      artist: trackArtist,
      album: trackAlbum,
      year: trackYear,
      genres: trackGenres,
    );

    return track;
  }

  /// Reads a batch of tags away from the UI isolate. The returned maps contain
  /// only isolate-safe primitive values.
  Future<List<Map<String, Object?>>> loadTrackMetadataBatch(
    List<String> filePaths,
  ) {
    return Isolate.run(
      () => filePaths.map(_readTrackMetadata).toList(growable: false),
    );
  }

  bool editTrackTitle(String filePath, String newTitle) {
    try {
      File musicFile = File(filePath);
      updateMetadata(musicFile, (metadata) {
        metadata.setTitle(newTitle);
      });
    } on Exception {
      return false;
    }
    return true;
  }

  Future<List<bool>> editTrackArtists(Map<String, String> artistByPath) {
    return editTrackTags({
      for (final entry in artistByPath.entries)
        entry.key: {'artist': entry.value},
    });
  }

  Future<List<bool>> editTrackAlbums(Map<String, String> albumByPath) {
    return editTrackTags({
      for (final entry in albumByPath.entries)
        entry.key: {'album': entry.value},
    });
  }

  Future<List<bool>> editTrackTags(
    Map<String, Map<String, String>> updatesByPath,
  ) {
    return Isolate.run(
      () => updatesByPath.entries
          .map((entry) => _writeTrackTags(entry.key, entry.value))
          .toList(growable: false),
    );
  }

  Future<Uint8List?> loadEmbeddedAlbumCover(String filePath) => Isolate.run(() {
    try {
      final metadata = readMetadata(File(filePath), getImage: true);
      return metadata.pictures.isEmpty ? null : metadata.pictures.first.bytes;
    } catch (_) {
      return null;
    }
  });

  bool editTrackMetadata(String filePath, Track track) {
    try {
      File musicFile = File(filePath);
      updateMetadata(musicFile, (metadata) {
        metadata.setTitle(track.title);
        metadata.setArtist(track.artist);
        metadata.setAlbum(track.album);
        metadata.setYear(track.year);
        metadata.setGenres(track.genres ?? const []);
      });
    } on Exception {
      print("Error updating track file!");
      return false;
    }
    return true;
  }

  Uint8List? getAlbumCover(Track track) {
    File musicFile = File(track.path);
    final metaData = readMetadata(musicFile, getImage: true);
    return metaData.pictures.isNotEmpty ? metaData.pictures[0].bytes : null;
  }
}

bool _writeTrackTags(String filePath, Map<String, String> updates) {
  try {
    updateMetadata(File(filePath), (metadata) {
      final artist = updates['artist'];
      if (artist != null) metadata.setArtist(artist);
      final album = updates['album'];
      if (album != null) metadata.setAlbum(album);
    });
    return true;
  } catch (_) {
    return false;
  }
}

Map<String, Object?> _readTrackMetadata(String filePath) {
  try {
    final metadata = readMetadata(File(filePath), getImage: false);
    return {
      'path': filePath,
      'title': metadata.title ?? '',
      'durationMicros': metadata.duration?.inMicroseconds ?? 0,
      'artist': metadata.artist ?? 'Unknown Artist',
      'album': metadata.album,
      'year': metadata.year?.year,
      'genres': metadata.genres,
    };
  } catch (_) {
    return {
      'path': filePath,
      'title': '',
      'durationMicros': 0,
      'artist': 'Unknown Artist',
      'album': null,
      'year': null,
      'genres': null,
    };
  }
}
