import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';
import 'package:audio_decode/audio_decode.dart';
import 'package:tunomize/domain/models/song_clip.dart';

typedef ClipFx = ({
  double speed,
  double fadeIn,
  double fadeOut,
  double room,
  double bass,
});
const dry = (speed: 1.0, fadeIn: 0.0, fadeOut: 0.0, room: 0.0, bass: 0.0);
typedef ClipWave = ({List<double> peaks, List<int> beats});

PcmAudio _read(String path) {
  final file = File(path);
  if (file.lengthSync() > 48000000) {
    throw const FormatException('Source exceeds 48 MB.');
  }
  final bytes = file.readAsBytesSync();
  if (audioInfo(bytes).duration.inSeconds > 600) {
    throw const FormatException('Source exceeds ten minutes.');
  }
  return decodeAudio(bytes);
}

Future<ClipWave> waveform(String path) =>
    Isolate.run(() => measureWave(_read(path)));
ClipWave measureWave(PcmAudio pcm) {
  final peaks = <double>[], beats = <int>[];
  final step = max(1, pcm.sampleRate ~/ 100) * pcm.channels;
  double baseline = 0;
  for (int i = 0; i < pcm.samples.length; i += step) {
    double energy = 0, peak = 0;
    final end = min(i + step, pcm.samples.length);
    for (int j = i; j < end; j++) {
      final v = pcm.samples[j].abs() / 32768;
      peak = max(peak, v);
      energy += v * v;
    }
    peaks.add(peak);
    energy /= end - i;
    final ms = (i * 1000 / (pcm.sampleRate * pcm.channels)).round();
    if (energy > max(.002, baseline * 2.5) &&
        (beats.isEmpty || ms - beats.last >= 180)) {
      beats.add(ms);
    }
    baseline = .85 * baseline + .15 * energy;
  }
  return (peaks: peaks, beats: beats);
}

int snapBeat(int ms, List<int> beats) {
  var best = ms, distance = 201;
  for (final beat in beats) {
    final d = (beat - ms).abs();
    if (d < distance) {
      best = beat;
      distance = d;
    }
  }
  return best;
}

Future<Uint8List> renderClips(List<(SongClip, ClipFx)> parts, double overlap) =>
    Isolate.run(() => encodeWav(mixClips(parts, overlap, _read)));

PcmAudio mixClips(
  List<(SongClip, ClipFx)> parts,
  double overlap,
  PcmAudio Function(String) read,
) {
  const rate = 44100;
  final lengths = [
    for (final (c, fx) in parts)
      ((c.end - c.start) * rate / 1000 / fx.speed).round(),
  ];
  final frames = lengths.fold<int>(0, (a, b) => a + b);
  if (frames <= 0 || frames > rate * 300) {
    throw const FormatException('Choose up to five minutes of clips.');
  }
  final result = Int16List(frames * 2);
  int cursor = 0, previous = 0;
  for (int i = 0; i < parts.length; i++) {
    final (clip, fx) = parts[i];
    final pcm = read(clip.path);
    final length = lengths[i];
    final blend = min((overlap * rate).round(), min(previous, length) ~/ 2);
    cursor -= blend;
    final first = clip.start * pcm.sampleRate / 1000;
    final limit = min(
      pcm.samples.length ~/ pcm.channels,
      (clip.end * pcm.sampleRate / 1000).ceil(),
    );
    if (limit <= first ||
        limit + pcm.sampleRate ~/ 10 < clip.end * pcm.sampleRate / 1000) {
      throw const FormatException('Clip exceeds decoded audio.');
    }
    for (int channel = 0; channel < 2; channel++) {
      double low = 0;
      final echo = Float64List(3511 + channel * 412);
      for (int j = 0; j < length; j++) {
        final pos = first + j * fx.speed * pcm.sampleRate / rate;
        final frame = min(limit - 1, pos.floor());
        double sample(int k) =>
            pcm.samples[k * pcm.channels + channel % pcm.channels].toDouble();
        final v =
            sample(frame) +
            (sample(min(frame + 1, limit - 1)) - sample(frame)) *
                (pos - pos.floor());
        low += .025 * (v - low);
        final slot = j % echo.length;
        final wet = v + low * fx.bass + echo[slot] * fx.room;
        echo[slot] = v + echo[slot] * .48;
        final gain = min(
          1.0,
          min(
            fx.fadeIn == 0 ? 1.0 : j / (rate * fx.fadeIn),
            fx.fadeOut == 0 ? 1.0 : (length - 1 - j) / (rate * fx.fadeOut),
          ),
        );
        final k = (cursor + j) * 2 + channel;
        final t = j < blend ? j / blend : 1.0;
        result[k] = (result[k] * (1 - t) + wet * gain * t).round().clamp(
          -32768,
          32767,
        );
      }
    }
    previous = length;
    cursor += length;
  }
  return PcmAudio(
    sampleRate: rate,
    channels: 2,
    samples: Int16List.sublistView(result, 0, cursor * 2),
  );
}
