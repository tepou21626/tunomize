import 'dart:io';
import 'dart:isolate';
import 'package:crypto/crypto.dart';
import 'package:tunomize/domain/models/track.dart';

typedef Candidate = ({Track song, int bytes, DateTime modified, String? hash});
typedef Matches = ({
  List<List<Candidate>> exact,
  List<List<Candidate>> similar,
  int skipped,
});

String _key(String value) =>
    value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

(String, String) duplicateKey(String title, String artist) =>
    (_key(title), _key(artist));

/// Never rely on an old scan to decide that a second copy still exists.
Future<bool> stillMatched(Candidate item, List<Candidate> group, bool exact) =>
    Isolate.run(() async {
      Future<bool> unchanged(Candidate candidate) async {
        final file = File(candidate.song.path);
        try {
          final stat = await file.stat();
          if (stat.size != candidate.bytes ||
              stat.modified != candidate.modified) {
            return false;
          }
          return candidate.hash == null ||
              (await sha256.bind(file.openRead()).first).toString() ==
                  candidate.hash;
        } on FileSystemException {
          return false;
        }
      }

      if (!await unchanged(item)) return false;
      for (final other in group) {
        if (other.song.path == item.song.path ||
            (exact && other.hash != item.hash)) {
          continue;
        }
        if (await unchanged(other)) return true;
      }
      return false;
    });

/// Only read full contents when at least two files have the same size.
Future<Matches> findDuplicates(List<Track> songs) => Isolate.run(() async {
  final sizes = <int, List<(Track, DateTime)>>{};
  final seen = <String>{};
  var skipped = 0;
  for (final song in songs) {
    if (!seen.add(song.path)) continue;
    final stat = await File(song.path).stat();
    if (stat.type != FileSystemEntityType.file || stat.size <= 0) {
      skipped++;
      continue;
    }
    (sizes[stat.size] ??= []).add((song, stat.modified));
  }
  final exact = <String, List<Candidate>>{};
  final similar = <(String, String), List<Candidate>>{};
  for (final entry in sizes.entries) {
    for (final (song, modified) in entry.value) {
      String? hash;
      if (entry.value.length > 1) {
        try {
          hash = (await sha256.bind(File(song.path).openRead()).first)
              .toString();
        } on FileSystemException {
          skipped++;
          continue;
        }
      }
      final item = (
        song: song,
        bytes: entry.key,
        modified: modified,
        hash: hash,
      );
      if (hash != null) (exact[hash] ??= []).add(item);
      final key = duplicateKey(song.title, song.artist);
      if (key.$1.isNotEmpty && key.$2.isNotEmpty) {
        (similar[key] ??= []).add(item);
      }
    }
  }
  return (
    exact: exact.values.where((g) => g.length > 1).toList(),
    similar: similar.values
        .where(
          (g) =>
              g.length > 1 &&
              (g.first.hash == null || g.any((c) => c.hash != g.first.hash)),
        )
        .toList(),
    skipped: skipped,
  );
});
