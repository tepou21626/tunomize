import 'package:flutter_test/flutter_test.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/domain/library_health.dart';
import 'package:tunomize/data/services/file_service.dart';

void main() {
  const root = String.fromEnvironment('HEALTH_MUSIC_DIR');
  test(
    'read-only library audit',
    () async {
      final tracks = <Track>[];
      final failed = <String, int>{};
      final files = FileService();
      await for (final file in files.scanMp3Files(root)) {
        try {
          tracks.add(files.loadTrackDataFromPath(file.path));
        } catch (e) {
          final key = e.runtimeType.toString();
          failed[key] = (failed[key] ?? 0) + 1;
        }
      }
      final watch = Stopwatch()..start();
      final report = inspectLibrary(tracks);
      // ignore: avoid_print
      print(
        'Read: ${tracks.length}, failed: $failed, analysis: ${watch.elapsedMilliseconds}ms, counts: ${report.map((k, v) => MapEntry(k.name, v.length))}',
      );
      expect(tracks, isNotEmpty);
    },
    skip: root.isEmpty,
    timeout: const Timeout(Duration(minutes: 10)),
  );
}
