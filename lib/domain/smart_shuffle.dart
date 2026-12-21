import 'dart:collection';
import 'dart:math';
import 'package:tunomize/domain/models/track.dart';

enum ShuffleMode {
  random('Random', 'Mix all songs equally'),
  balanced('Balanced', 'Avoid consecutive songs by the same artist'),
  discovery('Discovery', 'Favor less-played songs'),
  favorites('Favorites', 'Give liked songs three times the weight'),
  fresh('Fresh', 'Play the last 50 distinct songs later, oldest first');

  const ShuffleMode(this.label, this.description);
  final String label;
  final String description;
}

// Return indices so even repeated occurrences of one track stay distinct.
List<int> shuffleSlots(
  List<Track> tracks,
  ShuffleMode mode, {
  int? current,
  required bool Function(Track) isLiked,
  required List<String> recent,
  Random? random,
}) {
  final rng = random ?? Random();
  final slots = [
    for (var i = 0; i < tracks.length; i++)
      if (i != current) i,
  ]..shuffle(rng);
  switch (mode) {
    case ShuffleMode.random:
      break;
    case ShuffleMode.balanced:
      _balance(slots, tracks, current, rng);
    case ShuffleMode.discovery:
    case ShuffleMode.favorites:
      // Independent exponential waiting times sample without replacement.
      final scores = List<double>.filled(tracks.length, 0);
      for (final i in slots) {
        final weight = mode == ShuffleMode.discovery
            ? 1 / sqrt(1 + max(0, tracks[i].playCount))
            : isLiked(tracks[i])
            ? 3.0
            : 1.0;
        scores[i] = -log(1 - rng.nextDouble()) / weight;
      }
      slots.sort((a, b) => scores[a].compareTo(scores[b]));
    case ShuffleMode.fresh:
      final buckets = <String, List<int>>{for (final path in recent) path: []};
      slots.removeWhere((i) {
        final bucket = buckets[tracks[i].path];
        bucket?.add(i);
        return bucket != null;
      });
      slots.addAll(buckets.values.expand((group) => group));
  }
  if (current != null) slots.insert(0, current);
  return slots;
}

void _balance(List<int> slots, List<Track> tracks, int? current, Random rng) {
  String artist(int i) => tracks[i].artist.trim().toLowerCase();
  final groups = <String, List<int>>{};
  for (final i in slots) {
    (groups[artist(i)] ??= []).add(i);
  }
  // Take the largest eligible group first so dominant artists don't pile
  // up at the end. Remove groups before mutating their sort keys.
  final ties = <String, double>{
    for (final key in groups.keys) key: rng.nextDouble(),
  };
  final available = SplayTreeSet<String>((a, b) {
    final size = groups[b]!.length.compareTo(groups[a]!.length);
    if (size != 0) return size;
    final tie = ties[a]!.compareTo(ties[b]!);
    return tie != 0 ? tie : a.compareTo(b);
  })..addAll(groups.keys);
  var previous = current == null ? null : artist(current);
  for (var i = 0; i < slots.length; i++) {
    final first = available.first;
    final key = first == previous && available.length > 1
        ? available.elementAt(1)
        : first;
    available.remove(key);
    slots[i] = groups[key]!.removeLast();
    if (groups[key]!.isNotEmpty) {
      ties[key] = rng.nextDouble();
      available.add(key);
    }
    previous = key;
  }
}
