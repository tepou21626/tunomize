import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:audio_metadata_reader/audio_metadata_reader.dart';

class FileService {
  /// Returns all mp3 files under [directoryPath]
  Future<List<FileSystemEntity>> listMp3Files(String directoryPath) async {
    final directory = Directory(directoryPath);

    if (!await directory.exists()) {
      throw Exception("Directory does not exist: $directoryPath");
    }

    // List files and filter by .mp3 extension
    final files = directory
        .listSync(recursive: true, followLinks: false)
        .where(
          (entity) =>
              entity is File && entity.path.toLowerCase().endsWith('.mp3'),
        )
        .toList();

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

  bool editTrackMetadata(String filePath, String? newTitle, String? newArtist) {
    try {
      File musicFile = File(filePath);
      updateMetadata(musicFile, (metadata) {
        if (newTitle != null) metadata.setTitle(newTitle);
        if (newArtist != null) metadata.setArtist(newArtist);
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
