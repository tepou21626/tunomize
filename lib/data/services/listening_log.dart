import 'package:tunomize/data/services/options.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'database_service.dart';

/// Measure elapsed playback instead of adding song durations or seek distances.
class ListeningLog {
  ListeningLog(this.database, Stream<PlayerState> states) {
    options.addListener(_sync);
    _events = states.listen((state) {
      _playing =
          state.playing && state.processingState == ProcessingState.ready;
      _sync();
    });
  }
  bool _playing = false;
  void _sync() {
    playing = _playing;
    syncWake();
    final audible = _playing && !Option.private.enabled;
    if (audible == _watch.isRunning) return;
    if (audible) {
      _watch.start();
      _timer = Timer.periodic(const Duration(seconds: 15), (_) => flush());
    } else {
      _watch.stop();
      _timer?.cancel();
      flush();
    }
  }

  final DatabaseService database;
  late final StreamSubscription<PlayerState> _events;
  final _watch = Stopwatch();
  Timer? _timer;
  Future<void> _pending = Future.value();

  Future<void> flush() {
    final elapsed = _watch.elapsedMilliseconds;
    if (elapsed == 0) return _pending;
    _watch.reset();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final beforeMidnight = (elapsed - now.difference(today).inMilliseconds)
        .clamp(0, elapsed);
    _pending = _pending
        .then((_) async {
          if (beforeMidnight > 0) {
            await database.addListeningTime(
              DatabaseService.dayKey(
                today.subtract(const Duration(milliseconds: 1)),
              ),
              beforeMidnight,
            );
          }
          if (elapsed > beforeMidnight) {
            await database.addListeningTime(
              DatabaseService.dayKey(now),
              elapsed - beforeMidnight,
            );
          }
        })
        .catchError((Object e) {
          debugPrint('Could not save listening time: $e');
        });
    return _pending;
  }

  Future<List<Map<String, Object?>>> days() async {
    await flush();
    return database.listeningDays();
  }

  void dispose() {
    options.removeListener(_sync);
    _events.cancel();
    _timer?.cancel();
    _watch.stop();
    flush();
  }
}
