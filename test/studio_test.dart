import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:just_audio/just_audio.dart';
import 'package:tunomize/data/repositories/playback_repository.dart';
import 'package:tunomize/data/services/studio_preview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/data/services/mp3_gain.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'package:tunomize/ui/studio/studio_screen.dart';

class _Main extends Fake implements PlaybackRepository {
  @override
  final ValueNotifier<TrackStatus> status = ValueNotifier(TrackStatus.PLAYING);
  @override
  final ValueNotifier<double> currentVolume = ValueNotifier(.6);
  @override
  void pause() => status.value = TrackStatus.PAUSED;
}

class _Audio extends Fake implements AudioPlayer {
  String? source;
  bool started = false;
  @override
  double volume = 0;
  @override
  Duration position = Duration.zero;
  @override
  Duration get duration => const Duration(minutes: 3);
  @override
  Stream<PlayerState> get playerStateStream => states.stream;
  final states = StreamController<PlayerState>.broadcast(sync: true);
  @override
  bool get playing => started;
  @override
  ProcessingState get processingState => ProcessingState.ready;
  @override
  PlayerState get playerState => PlayerState(playing, processingState);
  @override
  Stream<Duration> get positionStream => const Stream.empty();
  @override
  Future<void> play() async => started = true;
  @override
  Future<void> pause() async => started = false;
  @override
  Future<void> seek(Duration? value, {int? index}) async => position = value!;
  @override
  Future<void> setVolume(double value) async => volume = value;
  @override
  Future<Duration?> setFilePath(
    String filePath, {
    Duration? initialPosition,
    bool preload = true,
    dynamic tag,
  }) async {
    source = filePath;
    position = Duration.zero;
    return duration;
  }

  @override
  Future<void> clearAudioSources() async => source = null;
  @override
  Future<void> dispose() => states.close();
}

class _Library extends Fake with ChangeNotifier implements CollectionViewModel {
  @override
  final tracks = [
    Track(
      title: 'Orbit',
      artist: 'Band',
      path: 'orbit.mp3',
      duration: Duration.zero,
    ),
  ];
  @override
  Future<Uint8List?> loadTrackArtwork(Track track) async => null;
}

void main() {
  test('visualizer reads frame gain without modifying source', () {
    final frame = Uint8List(417)..setAll(0, [255, 251, 144, 0]);
    final data = Uint8List.fromList([...frame, ...frame]);
    data.fillRange(421, 453, 255);
    final original = data.toList();
    final result = measureFrames(data);
    expect(result.levels, [0, 255]);
    expect(result.frameMs, closeTo(26.122, .001));
    expect(data, original);
  });
  testWidgets('first preview tap survives a delayed paused event', (
    tester,
  ) async {
    final audio = _Audio();
    final preview = StudioPreview(_Main(), player: audio);
    addTearDown(preview.dispose);
    final paused = audio.playerState;
    preview.play('orbit.mp3', 0);
    await tester.pump(Duration.zero);
    expect(audio.started, isTrue);
    audio.states.add(paused);
    expect(preview.active, isTrue);
    expect(audio.started, isTrue);

    await audio.pause();
    audio.states.add(audio.playerState);
    expect(preview.active, isFalse);
  });

  test(
    'preview uses export gain, preserves position and yields to main playback',
    () async {
      final folder = await Directory.systemTemp.createTemp('studio-test-');
      addTearDown(() => folder.delete(recursive: true));
      final frame = Uint8List(417)..setAll(0, [255, 251, 144, 0]);
      frame.fillRange(4, 36, 100);
      final original = [...frame, ...frame];
      final song = await File('${folder.path}/song.mp3').writeAsBytes(original);
      final main = _Main();
      final audio = _Audio();
      final preview = StudioPreview(main, player: audio);
      addTearDown(preview.dispose);
      Future<void> ready() async {
        final done = Completer<void>();
        void changed() {
          if (!preview.loading && !done.isCompleted) done.complete();
        }

        preview.addListener(changed);
        await done.future.timeout(const Duration(seconds: 5));
        preview.removeListener(changed);
        expect(preview.error, isNull);
        expect(audio.started, isTrue);
      }

      preview.play(song.path, 2);
      await ready();
      expect(main.status.value, TrackStatus.PAUSED);
      expect(audio.volume, .6);
      final first = File(audio.source!);
      expect(await first.readAsBytes(), await renderMp3(song.path, 2));
      await preview.seek(const Duration(seconds: 20));
      preview.play(song.path, 1, adjusting: true);
      preview.play(song.path, -3, adjusting: true);
      await ready();
      expect(audio.position, const Duration(seconds: 20));
      expect(await first.exists(), isFalse);
      final second = File(audio.source!);
      expect(await second.readAsBytes(), await renderMp3(song.path, -3));
      main.status.value = TrackStatus.PLAYING;
      expect(audio.started, isFalse);
      await preview.reset();
      expect(await second.exists(), isFalse);
      expect(await song.readAsBytes(), original);
    },
  );
  test(
    'stereo gain touches only four gain fields and preserves tags and Xing',
    () {
      final frame = Uint8List(417)..setAll(0, [255, 251, 144, 0]);
      final xing = Uint8List.fromList(frame)..setAll(36, 'Xing'.codeUnits);
      final tag = Uint8List(128)..setAll(0, 'TAG'.codeUnits);
      final bytes = Uint8List.fromList([
        73,
        68,
        51,
        4,
        0,
        0,
        0,
        0,
        0,
        1,
        19,
        ...xing,
        ...frame,
        ...tag,
      ]);
      final original = Uint8List.fromList(bytes);
      final expected = Uint8List.fromList(bytes);
      const side = 11 + 417 + 4;
      // MPEG-1 stereo gain fields begin at bits 41, 100, 159 and 218.
      expected[side + 5] = 2;
      expected[side + 13] = 64;
      expected[side + 20] = 8;
      expected[side + 27] = 1;
      adjustMp3Gain(bytes, 4);
      expect(bytes, expected);
      adjustMp3Gain(bytes, -4);
      expect(bytes, original);
    },
  );

  test('MPEG-2 mono and padded frames saturate without wrapping', () {
    final frame = Uint8List(209)..setAll(0, [255, 243, 130, 192]);
    final bytes = Uint8List.fromList([...frame, ...frame]);
    adjustMp3Gain(bytes, -1);
    expect(bytes, [...frame, ...frame]);
    adjustMp3Gain(bytes, 4);
    expect(bytes[8], 16);
    expect(bytes[209 + 8], 16);
  });

  test('rejects truncated, protected and non-MP3 input', () {
    for (final header in [
      [255, 251, 144, 0],
      [255, 250, 144, 0],
      [0, 1, 2, 3],
    ]) {
      expect(
        () => adjustMp3Gain(Uint8List.fromList(header), 2),
        throwsFormatException,
      );
    }
  });

  testWidgets('Studio selects a song, raises and lowers gain, and resets', (
    tester,
  ) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<CollectionViewModel>.value(
        value: _Library(),
        child: const MaterialApp(home: Scaffold(body: StudioScreen())),
      ),
    );
    await tester.tap(find.text('Select a song'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Orbit');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Band'));
    await tester.pumpAndSettle();
    expect(find.text('Save MP3 copy'), findsOneWidget);
    await tester.tap(find.byTooltip('Louder'));
    await tester.pumpAndSettle();
    expect(find.text('+1.5 dB'), findsOneWidget);
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    expect(find.text('0.0 dB'), findsOneWidget);
    await tester.tap(find.byTooltip('Quieter'));
    await tester.pumpAndSettle();
    expect(find.text('-1.5 dB'), findsOneWidget);
  });
}
