import 'tag_file.dart';
import 'dart:io';
import 'dart:isolate';
import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:flutter/foundation.dart';
import 'package:tunomize/domain/models/track.dart';
import 'database_service.dart';

class TagChanges {
  const TagChanges({
    this.artist,
    this.album,
    this.year,
    this.genres,
    this.tags,
  });
  final String? artist, album;
  final int? year;
  final List<String>? genres, tags;
  bool get libraryOnly =>
      artist == null && album == null && year == null && genres == null;
  List<String> merged(Track song) =>
      Track.parseTags([...song.tags, ...?tags].join(','));

  Track apply(Track source) {
    final track = source.clone();
    if (artist != null) track.artist = artist!;
    if (album != null) track.album = album;
    if (year != null) track.year = DateTime(year!);
    if (genres != null) track.genres = genres!.toList();
    if (tags != null) track.tags = merged(source);
    return track;
  }

  List<String> describe(Track song) => [
    if (tags != null && !listEquals(song.tags, merged(song)))
      'Tags: ${song.tags.join(", ")} → ${merged(song).join(", ")}',
    if (artist != null && song.artist != artist)
      'Artist: ${song.artist} → $artist',
    if (album != null && song.album != album)
      'Album: ${song.album ?? "—"} → $album',
    if (year != null && song.year?.year != year)
      'Year: ${song.year?.year ?? "—"} → $year',
    if (genres != null && !listEquals(song.genres, genres))
      'Genres: ${song.genres?.join(", ") ?? "—"} → ${genres!.join(", ")}',
  ];
}

Future<void> _writeCopy(String path, TagChanges changes) => Isolate.run(() {
  final file = File(path);
  withTagFile(
    file,
    (source) => updateMetadata(source, (tags) {
      if (tags is! Mp3Metadata) {
        throw const FormatException('Expected MP3 tags');
      }
      if (changes.artist != null) tags.setArtist(changes.artist!);
      if (changes.album != null) tags.setAlbum(changes.album!);
      if (changes.year != null) tags.setYear(DateTime(changes.year!));
      if (changes.genres != null) {
        tags.contentType = null;
        tags.setGenres(changes.genres!);
      }
    }),
  );
  final saved = withTagFile(
    file,
    (source) => readLibraryMetadata(source, getImage: false),
  );
  if ((changes.artist != null && saved.artist != changes.artist) ||
      (changes.album != null && saved.album != changes.album) ||
      (changes.year != null && saved.year?.year != changes.year) ||
      (changes.genres != null && !listEquals(changes.genres, saved.genres))) {
    throw const FormatException('Could not verify written tags');
  }
});

/// Stage on the same volume. Preserve the original if a rollback itself fails.
Future<void> saveBatchTags(
  DatabaseService database,
  Track track,
  TagChanges changes,
) async {
  if (changes.libraryOnly) {
    final tags = changes.merged(track);
    await database.updateTags(track.path, tags);
    track.tags = tags;
    return;
  }
  final original = File(track.path);
  final before = await original.stat();
  final dir = await original.parent.createTemp('.tunomize-');
  final staged = File('${dir.path}/edited.mp3');
  final backup = File('${dir.path}/original.bak');
  var keep = false;
  try {
    await original.copy(backup.path);
    await backup.copy(staged.path);
    await _writeCopy(staged.path, changes);
    final current = await original.stat();
    if (current.modified != before.modified || current.size != before.size) {
      throw StateError('File changed during editing');
    }
    final updated = changes.apply(track);
    await staged.rename(original.path);
    keep = true;
    try {
      if (!await database.editTrack(track, updated)) {
        throw StateError('Library update failed');
      }
    } catch (_) {
      try {
        await backup.rename(original.path);
      } on FileSystemException {
        throw StateError(
          'Could not roll back the change. Original saved at ${backup.path}',
        );
      }
      keep = false;
      rethrow;
    }
    keep = false;
    updated.playCount = track.playCount;
    track.copyFrom(updated);
  } finally {
    if (!keep) {
      try {
        await dir.delete(recursive: true);
      } on FileSystemException catch (e) {
        debugPrint('Temporary edit folder retained: $e');
      }
    }
  }
}
