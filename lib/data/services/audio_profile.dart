import 'dart:io';
import 'dart:isolate';
import 'package:audio_decode/audio_decode.dart';

typedef AudioProfile = ({Duration intro, Duration outro});
const unchanged = (intro: Duration.zero, outro: Duration.zero);

/// Count quiet 50 ms frames at the edges of the track.
AudioProfile measure(Iterable<PcmAudio> excerpts) {
  var heardAudio = false;
  var leading = 0, trailing = 0;
  for (final pcm in excerpts) {
    final size = pcm.sampleRate ~/ 20 * pcm.channels;
    final samples = pcm.samples;
    for (var i = 0; i + size <= samples.length; i += size) {
      double sum = 0;
      for (var j = i; j < i + size; j++) {
        final v = samples[j] / 32768;
        sum += v * v;
      }
      final power = sum / size;
      if (power < 0.00001) {
        if (!heardAudio) leading++;
        trailing++;
      } else {
        trailing = 0;
        heardAudio = true;
      }
    }
  }
  if (!heardAudio) return unchanged;
  Duration trim(int frames) =>
      frames < 6 ? Duration.zero : Duration(milliseconds: (frames - 2) * 50);
  return (intro: trim(leading), outro: trim(trailing));
}

Iterable<PcmAudio> _samples(RandomAccessFile file) sync* {
  final length = file.lengthSync();
  final header = file.readSync(10);
  var start = 0;
  if (header.length == 10 && String.fromCharCodes(header.take(3)) == 'ID3') {
    start = 10 + header.skip(6).fold<int>(0, (n, x) => n * 128 + (x & 127));
  }
  // Bound memory and decoding cost even for multi-hour recordings.
  const window = 192 * 1024;
  final bytes = length - start;
  if (bytes <= 0) return;
  if (bytes <= window * 3) {
    file.setPositionSync(start);
    yield decodeMp3(file.readSync(bytes));
    return;
  }
  for (final offset in [
    start,
    start + (bytes - window) ~/ 2,
    length - window,
  ]) {
    file.setPositionSync(offset);
    yield decodeMp3(file.readSync(window));
  }
}

Future<AudioProfile> analyzeTrack(String path) async {
  try {
    return await Isolate.run(() {
      final file = File(path).openSync();
      try {
        return measure(_samples(file));
      } finally {
        file.closeSync();
      }
    });
  } catch (_) {
    return unchanged;
  }
}
