import 'dart:io';
import 'package:tunomize/data/services/file_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunomize/domain/discovery.dart';
import 'package:tunomize/domain/library_health.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/data/services/tag_file.dart';
import 'package:tunomize/ui/player/widgets/queue_tools.dart';

Track song(String path) => Track(
  title: path,
  artist: 'Band',
  album: 'LP',
  path: path,
  duration: Duration.zero,
);
void main() {
  test(
    'audio scan includes supported extensions and keeps MP3 filtering separate',
    () async {
      final dir = await Directory.systemTemp.createTemp('tunomize-formats-');
      addTearDown(() => dir.delete(recursive: true));
      for (final ext in ['mp3', 'M4A', 'ogg', 'WAV', 'flac', 'txt', 'part']) {
        await File('${dir.path}/track.$ext').create();
      }
      final files = FileService();
      expect(await files.scanAudioFiles(dir.path).length, 5);
      expect(await files.scanMp3Files(dir.path).length, 1);
    },
  );
  test(
    'discovery looks at the previous year and avoids recently played favorites',
    () {
      final a = song('a')..playCount = 2, b = song('b');
      final mixes = discoveryMixes(
        [a, b],
        [
          {'path': 'a', 'day': '2025-03-01'},
        ],
        (t) => t == a,
        seed: a,
        today: DateTime(2026, 3),
      );
      expect(mixes['Time machine'], [a]);
      expect(mixes['Forgotten favorites'], [a]);
      expect(mixes['Song radio'], [b]);
      expect(mixes['Finish the album'], [b]);
      expect(mixes['Deep cuts'], [b]);
    },
  );
  test('M3U keeps duplicate occurrences and skips ambiguous filenames', () {
    final songs = [song('a/one.mp3'), song('b/one.mp3'), song('two.mp3')];
    final result = matchQueue(
      ['one.mp3', 'two.mp3', 'two.mp3'],
      songs,
      portable: true,
    );
    expect(result.missing, 1);
    expect(result.tracks, [songs.last, songs.last]);
  });
  test('ReplayGain never boosts or uses invalid tags', () {
    expect(gainFactor('-6.02 dB'), closeTo(.5, .001));
    expect(gainFactor('NaN'), 1);
    expect(gainFactor('6 dB'), 1);
  });
  test('50k metadata checks retain each song once per issue', () {
    final songs = List.generate(50000, (i) => song('$i.mp3'));
    final timer = Stopwatch()..start();
    expect(inspectLibrary(songs)[HealthIssue.number], hasLength(50000));
    // ignore: avoid_print
    print('50k metadata checks: ${timer.elapsedMilliseconds} ms');
  });
}
