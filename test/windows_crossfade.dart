import 'dart:io';
import 'dart:async';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio_media_kit/just_audio_media_kit.dart';
import 'package:tunomize/data/services/music_player_service.dart';
import 'package:tunomize/domain/models/track.dart';

import 'package:just_audio/just_audio.dart';

// Run explicitly after a Windows debug build:
// flutter test test/windows_crossfade.dart
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('native MPV repeated crossfades', () async {
    JustAudioMediaKit.ensureInitialized(
      libmpv: File('build/windows/x64/runner/Debug/libmpv-2.dll').absolute.path,
    );
    final dir = await Directory.systemTemp.createTemp('tunomize_fade');
    addTearDown(() => dir.delete(recursive: true));
    Track song(int i) {
      // Silent mono PCM at 8 kHz, 16 bits per sample.
      final n = 32000 + i * 16000;
      final data = ByteData(44 + n);
      final bytes = data.buffer.asUint8List();
      void tag(int p, String s) => bytes.setAll(p, s.codeUnits);
      void num(int p, int v) => data.setUint32(p, v, Endian.little);
      tag(0, 'RIFF');
      num(4, 36 + n);
      tag(8, 'WAVEfmt ');
      num(16, 16);
      num(20, 65537);
      num(24, 8000);
      num(28, 16000);
      num(32, 1048578);
      tag(36, 'data');
      num(40, n);
      final f = File('${dir.path}/$i.wav')..writeAsBytesSync(bytes);
      return Track(
        title: 'test',
        artist: 'test',
        path: f.path,
        duration: Duration(seconds: 2 + i),
      );
    }

    final songs = [song(0), song(1)];
    final players = <AudioPlayer>[];
    final service = MusicPlayerService(
      createPlayer: () {
        final player = AudioPlayer();
        players.add(player);
        return player;
      },
    );
    await JustAudioMediaKit.setAudioFilter('equalizer=f=60:t=q:w=0.7:g=3');
    await service.setVolume(.6);

    await service.selectTrack(songs.first);
    unawaited(service.play());
    for (int i = 1; i <= 6; i++) {
      final duration = songs[(i - 1) % 2].duration;
      final position = await service.positionStream
          .firstWhere((p) => duration - p <= const Duration(seconds: 1))
          .timeout(const Duration(seconds: 5));
      Duration? handoff;
      await service.blend(
        songs[i % 2],
        duration - position,
        onHandoff: (elapsed, _) => handoff = elapsed,
      );
      unawaited(service.play());
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(players, hasLength(2));
      expect(handoff, isNull);
      final incoming = players[i % 2];
      final outgoing = players[(i + 1) % 2];
      expect(incoming.playing, isTrue);
      expect(outgoing.playing, isTrue);
      expect(incoming.volume, inExclusiveRange(0, .6));
      expect(outgoing.volume, inExclusiveRange(0, .6));
      expect(incoming.volume + outgoing.volume, closeTo(.6, .001));
      if (i == 6) {
        await JustAudioMediaKit.setAudioFilter('');
        await service.pause();
        expect(handoff, isNull);
        expect(incoming.playing, isFalse);
        expect(incoming.volume, 0);
        expect(outgoing.volume, .6);
      } else {
        await Future<void>.delayed(const Duration(milliseconds: 900));
        expect(handoff, greaterThan(Duration.zero));
        expect(outgoing.volume, 0);
        expect(incoming.volume, .6);
      }
      expect(outgoing.playing, isFalse);
    }
  });
}
