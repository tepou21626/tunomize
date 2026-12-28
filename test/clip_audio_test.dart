import 'dart:io';
import 'dart:typed_data';
import 'package:audio_decode/audio_decode.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunomize/data/services/clip_audio.dart';

void main() {
  const clip = (path: 'test', start: 0, end: 1000);
  PcmAudio tone(String path) => PcmAudio(
    sampleRate: 44100,
    channels: 1,
    samples: Int16List(44100)..fillRange(0, 44100, 12000),
  );
  test('file waveform and rendered WAV use the selected time range', () async {
    final dir = await Directory.systemTemp.createTemp('clip-test-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/sample.wav');
    await file.writeAsBytes(encodeWav(tone('test')));
    final wave = await waveform(file.path);
    expect(wave.peaks.length, 100);
    final part = (path: file.path, start: 250, end: 750);
    final bytes = await renderClips([(part, dry)], 0);
    expect(decodeWav(bytes).samples.length, 44100);
  });
  test('crossfade shortens the medley without summing full levels', () {
    final mix = mixClips([(clip, dry), (clip, dry)], .25, tone);
    expect(mix.samples.length, 44100 * 2 * 1.75);
    expect(mix.samples.every((s) => s == 12000), isTrue);
    expect(decodeWav(encodeWav(mix)).samples.length, mix.samples.length);
  });
  test('fades and speed affect only the rendered clip', () {
    const fx = (speed: 1.25, fadeIn: .1, fadeOut: .1, room: 0.0, bass: 0.0);
    final mix = mixClips([(clip, fx)], 0, tone);
    expect(mix.samples.length, 70560);
    expect(mix.samples.first, 0);
    expect(mix.samples.last, 0);
    expect(mix.samples[30000], 12000);
  });
  test('snapping only moves to nearby attacks', () {
    final pcm = tone('test');
    pcm.samples.fillRange(0, 22050, 0);
    final wave = measureWave(pcm);
    expect(wave.peaks.length, 100);
    expect(snapBeat(450, wave.beats), 500);
    expect(snapBeat(100, wave.beats), 100);
  });
}
