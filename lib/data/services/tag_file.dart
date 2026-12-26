import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'package:file/file.dart' as fs;
import 'package:file/local.dart';

double gainFactor(String value) {
  final db = double.tryParse(
    value.toLowerCase().replaceFirst(RegExp(r'\s*db\s*$'), '').trim(),
  );
  return db == null || !db.isFinite
      ? 1
      : math.pow(10, db.clamp(-60, 0) / 20).toDouble();
}

Future<double> replayGain(String path) => Isolate.run<double>(() {
  try {
    return withTagFile(File(path), (source) {
      final reader = source.openSync();
      if (!ID3v2Parser.canUserParser(reader)) return 1.0;
      final tags = ID3v2Parser(fetchImage: false).parse(reader) as Mp3Metadata;
      for (final entry in tags.customMetadata.entries) {
        if (entry.key.trim().toUpperCase() == 'REPLAYGAIN_TRACK_GAIN') {
          return gainFactor(entry.value);
        }
      }
      return 1.0;
    });
  } catch (_) {
    return 1.0;
  }
});

// audio_metadata_reader 1.4.2 opens format probes without closing them.
// On Windows even a completed read can then prevent a rename or deletion.
T withTagFile<T>(File source, T Function(File) action) {
  final file = _TagFile(source);
  try {
    return action(file);
  } finally {
    for (final reader in file.readers) {
      try {
        reader.closeSync();
      } on FileSystemException {
        // A parser may have closed its own handle already.
      }
    }
  }
}

class _TagFile extends fs.ForwardingFileSystemEntity<fs.File, File>
    with fs.ForwardingFile {
  _TagFile(this.delegate);
  @override
  final File delegate;
  final readers = <RandomAccessFile>[];
  @override
  final fileSystem = const LocalFileSystem();
  @override
  fs.File wrapFile(File delegate) => _TagFile(delegate);
  @override
  fs.Directory wrapDirectory(Directory delegate) =>
      fileSystem.directory(delegate.path);
  @override
  fs.Link wrapLink(Link delegate) => fileSystem.link(delegate.path);
  @override
  RandomAccessFile openSync({FileMode mode = FileMode.read}) {
    final handle = delegate.openSync(mode: mode);
    if (mode == FileMode.read) readers.add(handle);
    return handle;
  }
}

// The generic reader constructs DateTime(0) for absent years and throws
// on oversized ID3 dates, losing otherwise usable track and picture data.
AudioMetadata readLibraryMetadata(File source, {bool getImage = false}) {
  final reader = source.openSync();
  if (!ID3v2Parser.canUserParser(reader)) {
    return readMetadata(source, getImage: getImage);
  }
  final tags = ID3v2Parser(fetchImage: getImage).parse(reader) as Mp3Metadata;
  final year = [
    tags.originalReleaseYear,
    tags.year,
  ].whereType<int>().where((y) => y >= 1000 && y <= 9999).firstOrNull;
  return AudioMetadata(
      file: source,
      album: tags.album,
      artist: tags.bandOrOrchestra ?? tags.leadPerformer ?? tags.originalArtist,
      title: tags.songName,
      year: year == null ? null : DateTime(year),
      duration: tags.duration,
      trackNumber: tags.trackNumber,
      trackTotal: tags.trackTotal,
      discNumber: tags.discNumber,
      totalDisc: tags.totalDics,
      bitrate: tags.bitrate,
      language: tags.languages,
      lyrics: tags.lyric,
      sampleRate: tags.samplerate,
    )
    ..genres = tags.genres
    ..pictures = tags.pictures;
}
