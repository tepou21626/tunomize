import 'tag_file.dart';
import 'package:file/memory.dart';
import 'package:mime/mime.dart';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;
import 'dart:isolate';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:audio_metadata_reader/audio_metadata_reader.dart';

class GenreConflict implements Exception {
  const GenreConflict();
}

class FileService {
  Future<bool> missingNameTags(String path) => Isolate.run(
    () => withTagFile(File(path), (source) {
      final tags = readLibraryMetadata(source, getImage: false);
      return (tags.title?.trim().isEmpty ?? true) || missingArtist(tags.artist);
    }),
  );

  Future<bool> deleteAudio(String path) async {
    try {
      await File(path).delete();
      return true;
    } on FileSystemException {
      if (!Platform.isAndroid) rethrow;
      return await const MethodChannel(
            'tunomize/delete',
          ).invokeMethod<bool>('delete', path) ??
          false;
    }
  }

  /// Returns all mp3 files under [directoryPath]
  Future<List<FileSystemEntity>> listMp3Files(String directoryPath) =>
      scanMp3Files(directoryPath).toList();

  Stream<File> scanMp3Files(
    String directoryPath, {
    void Function()? onIncomplete,
  }) => scanAudioFiles(
    directoryPath,
    onIncomplete: onIncomplete,
  ).where((f) => f.path.toLowerCase().endsWith('.mp3'));

  Stream<File> scanAudioFiles(
    String directoryPath, {
    void Function()? onIncomplete,
  }) async* {
    final directory = Directory(directoryPath);

    if (!await directory.exists()) {
      onIncomplete?.call();
      return;
    }

    await for (final entity
        in directory.list(recursive: true, followLinks: false).handleError((
          Object error,
        ) {
          onIncomplete?.call();
          debugPrint('Skipping inaccessible music directory: $error');
        }, test: (error) => error is FileSystemException)) {
      if (entity is File &&
          RegExp(
            r'\.(mp3|m4a|ogg|flac|wav)$',
            caseSensitive: false,
          ).hasMatch(entity.path)) {
        yield entity;
      }
    }
  }

  /// Reads metadata and returns a `Track` data object.
  Track loadTrackDataFromPath(String filePath) {
    File musicFile = File(filePath);
    final metaData = withTagFile(
      musicFile,
      (source) => readLibraryMetadata(source, getImage: false),
    );

    // Track initialisation - Required fields.
    final names = resolveTrackNames(filePath, metaData.title, metaData.artist);
    String trackTitle = names.title;
    Duration trackDuration = metaData.duration ?? Duration();
    String trackArtist = names.artist;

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
      trackNumber: _positive(metaData.trackNumber),
      discNumber: _positive(metaData.discNumber),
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

  Future<Map<String, List<dynamic>>> indexedNames(List<String> paths) async {
    if (!Platform.isAndroid || paths.isEmpty) return {};
    try {
      return await const MethodChannel(
            'tunomize/media',
          ).invokeMapMethod<String, List<dynamic>>('names', paths) ??
          {};
    } on PlatformException catch (error) {
      debugPrint('Could not read Android media index: $error');
      return {};
    }
  }

  bool editTrackTitle(String filePath, String newTitle) {
    if (!filePath.toLowerCase().endsWith('.mp3')) return false;
    try {
      File musicFile = File(filePath);
      withTagFile(
        musicFile,
        (source) => updateMetadata(source, (metadata) {
          metadata.setTitle(newTitle);
        }),
      );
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
      final metadata = withTagFile(
        File(filePath),
        (source) => readLibraryMetadata(source, getImage: true),
      );
      final pictures = metadata.pictures.where((p) => p.bytes.isNotEmpty);
      final front = pictures.where(
        (p) => p.pictureType == PictureType.coverFront,
      );
      return (front.firstOrNull ?? pictures.firstOrNull)?.bytes;
    } catch (_) {
      return null;
    }
  });

  Future<void> replaceGenres(
    String path,
    List<String> expected,
    List<String> replacement,
  ) => Isolate.run(() {
    withTagFile(
      File(path),
      (source) => updateMetadata(source, (metadata) {
        if (metadata is! Mp3Metadata ||
            !listEquals(metadata.genres, expected)) {
          throw const GenreConflict();
        }
        metadata.contentType = null;
        metadata.setGenres(replacement);
      }),
    );
  });

  Future<bool> requestGenreWrites(List<String> paths) async {
    if (!Platform.isAndroid) return false;
    if (paths.length == 1) return requestTrackWrite(paths.single);
    return await const MethodChannel(
          'tunomize/write',
        ).invokeMethod<bool>('requestWrites', paths) ??
        false;
  }

  Future<bool> requestTrackWrite(String path) async {
    if (!Platform.isAndroid) return false;
    return await const MethodChannel(
          'tunomize/write',
        ).invokeMethod<bool>('requestWrite', path) ??
        false;
  }

  Future<bool> saveTrackMetadata(
    String path,
    Track track, {
    Uint8List? artwork,
  }) => _withWriteAccess(
    path,
    () => editTrackMetadata(path, track, artwork: artwork),
  );

  Future<bool> saveFrontCover(String path, Uint8List artwork) =>
      _withWriteAccess(path, () => _writeMetadata(path, null, artwork));

  Future<bool> _withWriteAccess(String path, bool Function() write) async {
    try {
      return write();
    } on FileSystemException catch (error) {
      // Android shared storage can reject a write with EPERM or EACCES.
      if (error.osError?.errorCode != 1 && error.osError?.errorCode != 13) {
        rethrow;
      }
      if (!await requestTrackWrite(path)) rethrow;
      return write();
    }
  }

  bool editTrackMetadata(String filePath, Track track, {Uint8List? artwork}) =>
      _writeMetadata(filePath, track, artwork);

  bool _writeMetadata(String filePath, Track? track, Uint8List? artwork) {
    if (!filePath.toLowerCase().endsWith('.mp3')) return false;
    try {
      final musicFile = File(filePath);
      final metadata = withTagFile(musicFile, (source) {
        try {
          return readAllMetadata(source);
        } on MetadataParserException {
          if (artwork == null) rethrow;
          final header = source.openSync().readSync(2);
          if (header.length != 2 ||
              header.first != 0xff ||
              (header.last & 0xe0) != 0xe0) {
            rethrow;
          }
          return Mp3Metadata();
        }
      });
      if (metadata is! Mp3Metadata) return false;
      if (artwork != null) {
        final mime = lookupMimeType('', headerBytes: artwork);
        if (mime == null || !mime.startsWith('image/')) {
          throw const FormatException('Unsupported cover image format');
        }
        metadata.pictures = [
          Picture(artwork, mime, PictureType.coverFront),
          ...metadata.pictures.where(
            (p) => p.pictureType != PictureType.coverFront,
          ),
        ];
      }
      if (track != null) {
        metadata.setTitle(track.title);
        final previousArtist =
            metadata.bandOrOrchestra ??
            metadata.leadPerformer ??
            metadata.originalArtist;
        if (metadata.leadPerformer == null ||
            metadata.leadPerformer == previousArtist) {
          metadata.leadPerformer = track.artist;
        }
        metadata.setArtist(track.artist);
        metadata.setAlbum(track.album);
        metadata.setYear(track.year);
        metadata.setTrackNumber(track.trackNumber);
        // setCD(null, ...) leaves the original TPOS frame intact.
        if (track.discNumber == null) {
          metadata.partOfSet = null;
        } else {
          metadata.setCD(track.discNumber, metadata.totalDics);
        }
        // The ID3 writer also emits the original TCON frame when present.
        metadata.contentType = null;
        metadata.setGenres(track.genres ?? const []);
      }
      _replaceMp3Tag(musicFile, metadata);
    } on FileSystemException {
      rethrow;
    } on Exception catch (error) {
      debugPrint('Could not update track tags: $error');
      return false;
    }
    return true;
  }
}

// Id3v4Writer prepends its output to the entire input. Encode the new tag
// separately so repeated edits don't accumulate old covers before the audio.
void _replaceMp3Tag(File file, Mp3Metadata metadata) {
  final tag = MemoryFileSystem().file('tag.mp3')..createSync();
  Id3v4Writer().write(tag, metadata);
  final bytes = file.readAsBytesSync();
  var start = 0;
  while (bytes.length - start >= 10 &&
      bytes[start] == 0x49 &&
      bytes[start + 1] == 0x44 &&
      bytes[start + 2] == 0x33) {
    var size = 0;
    for (var i = start + 6; i < start + 10; i++) {
      if (bytes[i] > 127) throw const FormatException('Invalid ID3 size');
      size = (size << 7) | bytes[i];
    }
    final footer = bytes[start + 3] == 4 && (bytes[start + 5] & 0x10) != 0;
    start += 10 + size + (footer ? 10 : 0);
  }
  if (start >= bytes.length) throw const FormatException('Missing MP3 audio');
  final output = BytesBuilder(copy: false)
    ..add(tag.readAsBytesSync())
    ..add(Uint8List.sublistView(bytes, start));
  file.writeAsBytesSync(output.takeBytes(), flush: true);
}

bool _writeTrackTags(String filePath, Map<String, String> updates) {
  if (!filePath.toLowerCase().endsWith('.mp3')) return false;
  try {
    withTagFile(
      File(filePath),
      (source) => updateMetadata(source, (metadata) {
        final artist = updates['artist'];
        if (artist != null) metadata.setArtist(artist);
        final album = updates['album'];
        if (album != null) metadata.setAlbum(album);
      }),
    );
    return true;
  } catch (_) {
    return false;
  }
}

int? _positive(int? value) => value != null && value > 0 ? value : null;

Map<String, Object?> _readTrackMetadata(String filePath) {
  try {
    final metadata = withTagFile(
      File(filePath),
      (source) => readLibraryMetadata(source, getImage: false),
    );
    return {
      'path': filePath,
      'title': metadata.title ?? '',
      'durationMicros': metadata.duration?.inMicroseconds ?? 0,
      'artist': metadata.artist ?? 'Unknown Artist',
      'album': metadata.album,
      'year': metadata.year?.year,
      'trackNumber': _positive(metadata.trackNumber),
      'discNumber': _positive(metadata.discNumber),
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

bool missingArtist(String? artist) => const {
  '',
  'unknown artist',
  'unkown artist',
  '<unknown>',
}.contains(artist?.trim().toLowerCase() ?? '');

({String title, String artist}) resolveTrackNames(
  String path,
  String? title,
  String? artist, [
  List<dynamic>? indexed,
]) {
  if (title != null && title.trim().isNotEmpty && !missingArtist(artist)) {
    return (title: title.trim(), artist: artist!.trim());
  }
  final stem = path
      .split(RegExp(r'[/\\]'))
      .last
      .replaceFirst(
        RegExp(r'\.(mp3|m4a|ogg|flac|wav)$', caseSensitive: false),
        '',
      )
      .trim();
  final separator = stem.indexOf(' - ');
  final prefix = separator > 0 ? stem.substring(0, separator).trim() : '';
  final split =
      prefix.isNotEmpty &&
      int.tryParse(prefix) == null &&
      separator + 3 < stem.length;
  final indexedTitle = (indexed?[0] as String?)?.trim() ?? '';
  final indexedArtist = indexed?[1] as String?;
  final fallback = split ? stem.substring(separator + 3).trim() : stem;
  return (
    title: title?.trim().isNotEmpty == true
        ? title!.trim()
        : indexedTitle.isNotEmpty && indexedTitle != stem
        ? indexedTitle
        : fallback.isEmpty
        ? 'Untitled'
        : fallback,
    artist: !missingArtist(artist)
        ? artist!.trim()
        : !missingArtist(indexedArtist)
        ? indexedArtist!.trim()
        : split
        ? prefix
        : 'Unknown Artist',
  );
}
