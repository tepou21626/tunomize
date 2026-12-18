import 'package:audio_service/audio_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunomize/data/services/playback_handler.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('tunomize/widget');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late PlaybackHandler handler;
  late List<MethodCall> calls;

  // Both audio_service streams deliver their notifications asynchronously.
  Future<void> flushUpdates() => Future<void>.delayed(Duration.zero);

  setUp(() async {
    calls = [];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    handler = PlaybackHandler()..connectHomeWidget();
    await flushUpdates();
  });

  tearDown(() {
    channel.setMethodCallHandler(null);
    messenger.setMockMethodCallHandler(channel, null);
  });

  const song = MediaItem(id: '1', title: 'First', artist: 'Artist');

  test(
    'Android widget starts empty and clears all metadata after removal',
    () async {
      const empty = {
        'title': null,
        'artist': null,
        'art': null,
        'playing': false,
      };
      expect(calls.last, isMethodCall('update', arguments: empty));

      handler.mediaItem.add(
        song.copyWith(artUri: Uri.file('/covers/first.jpg')),
      );
      await flushUpdates();
      expect(calls.last.arguments['title'], 'First');

      handler.mediaItem.add(null);
      await flushUpdates();
      expect(calls.last, isMethodCall('update', arguments: empty));
    },
  );

  test(
    'Android widget receives decoded artwork paths and clears stale covers',
    () async {
      handler.mediaItem.add(song);
      handler.playbackState.add(PlaybackState(playing: true));
      await flushUpdates();
      calls.clear();

      for (final path in ['/covers/a b.jpg', '/covers/new.jpg', null]) {
        handler.mediaItem.add(
          path == null ? song : song.copyWith(artUri: Uri.file(path)),
        );
        await flushUpdates();
        expect(
          calls.single,
          isMethodCall(
            'update',
            arguments: {
              'title': 'First',
              'artist': 'Artist',
              'art': path,
              'playing': true,
            },
          ),
        );
        calls.clear();
      }
    },
  );

  test(
    'Android widget ignores position and duration changes but publishes pause',
    () async {
      handler.mediaItem.add(song);
      handler.playbackState.add(PlaybackState(playing: true));
      await flushUpdates();
      calls.clear();

      handler.mediaItem.add(
        song.copyWith(duration: const Duration(minutes: 3)),
      );
      handler.playbackState.add(
        handler.playbackState.value.copyWith(
          updatePosition: const Duration(seconds: 12),
        ),
      );
      await flushUpdates();
      expect(calls, isEmpty);

      handler.playbackState.add(
        handler.playbackState.value.copyWith(playing: false),
      );
      await flushUpdates();
      expect(calls.single.arguments['playing'], isFalse);
    },
  );
}
