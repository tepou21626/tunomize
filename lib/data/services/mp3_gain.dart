import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

/// Process a private copy off the UI thread. Never open the source for writing.
Future<Uint8List> renderMp3(String path, int steps) => Isolate.run(() {
  final bytes = File(path).readAsBytesSync();
  adjustMp3Gain(bytes, steps);
  return bytes;
});

// MP3 side information gives an approximate envelope, not decoded PCM.
// Keep one byte per frame and avoid touching the audio file on disk.
typedef FrameEnvelope = ({Uint8List levels, double frameMs});

Future<FrameEnvelope> loadEnvelope(String path) => Isolate.run(() {
  final source = File(path);
  if (source.lengthSync() > 96 * 1024 * 1024) {
    throw const FormatException('File too large');
  }
  return measureFrames(source.readAsBytesSync());
});

FrameEnvelope measureFrames(Uint8List data) {
  final levels = BytesBuilder();
  final frameMs = _walkFrames(data, 0, levels);
  return (levels: levels.takeBytes(), frameMs: frameMs);
}

/// One Layer III global_gain step scales amplitude by 2^(1/4), about 1.5 dB.
/// Only publish the buffer if the entire frame walk succeeds.
void adjustMp3Gain(Uint8List data, int steps) {
  _walkFrames(data, steps, null);
}

double _walkFrames(Uint8List data, int steps, BytesBuilder? levels) {
  double frameMs = 0;
  const mpeg1Rates = [
    0,
    32,
    40,
    48,
    56,
    64,
    80,
    96,
    112,
    128,
    160,
    192,
    224,
    256,
    320,
  ];
  const lowRates = [
    0,
    8,
    16,
    24,
    32,
    40,
    48,
    56,
    64,
    80,
    96,
    112,
    128,
    144,
    160,
  ];
  const invalid = FormatException(
    'This MP3 is incomplete or uses an unsupported format.',
  );
  bool tag(int offset, String name) {
    if (offset + name.length > data.length) return false;
    for (var i = 0; i < name.length; i++) {
      if (data[offset + i] != name.codeUnitAt(i)) return false;
    }
    return true;
  }

  var offset = 0;
  while (tag(offset, 'ID3')) {
    if (offset + 10 > data.length) throw invalid;
    var size = 0;
    for (var i = 6; i < 10; i++) {
      final value = data[offset + i];
      if (value >= 128) throw invalid;
      size = (size << 7) | value;
    }
    final footer = data[offset + 3] == 4 && data[offset + 5] & 16 != 0;
    offset += 10 + size + (footer ? 10 : 0);
  }

  var frames = 0;
  while (offset < data.length) {
    final remaining = data.length - offset;
    if ((remaining == 128 && tag(offset, 'TAG')) ||
        tag(offset, 'APETAGEX') ||
        (data[offset] == 0 && data.skip(offset).every((b) => b == 0))) {
      break;
    }
    if (remaining < 4) throw invalid;
    final flags = data[offset + 1];
    final version = (flags >> 3) & 3;
    final mpeg1 = version == 3;
    final rate = data[offset + 2] >> 4;
    final sample = (data[offset + 2] >> 2) & 3;
    if (data[offset] != 255 ||
        flags & 0xe6 != 0xe2 ||
        version == 1 ||
        rate == 0 ||
        rate == 15 ||
        sample == 3) {
      throw invalid;
    }
    if (flags & 1 == 0 && levels == null) {
      throw const FormatException(
        'Studio does not support CRC-protected MP3s yet.',
      );
    }
    final hz =
        const [44100, 48000, 32000][sample] ~/
        (mpeg1
            ? 1
            : version == 2
            ? 2
            : 4);
    final kbps = (mpeg1 ? mpeg1Rates : lowRates)[rate];
    final padding = (data[offset + 2] >> 1) & 1;
    final size = (mpeg1 ? 144000 : 72000) * kbps ~/ hz + padding;
    final channels = data[offset + 3] >> 6 == 3 ? 1 : 2;
    frameMs = (mpeg1 ? 1152000 : 576000) / hz;
    final side = offset + 4 + (flags & 1 == 0 ? 2 : 0);
    final payload =
        side + (mpeg1 ? (channels == 1 ? 17 : 32) : (channels == 1 ? 9 : 17));
    if (size > remaining || payload > offset + size) throw invalid;
    final metadata =
        frames == 0 &&
        (tag(payload, 'Xing') ||
            tag(payload, 'Info') ||
            tag(offset + 36, 'VBRI'));
    if (!metadata) {
      // Skip reservoir pointer, private bits and MPEG-1 scfsi flags.
      // Each channel/granule starts with part2_3_length and big_values.
      var peak = 0;
      final count = channels * (mpeg1 ? 2 : 1);
      var bit = (mpeg1 ? 16 + 2 * channels : 8 + channels) + 12 + 9;
      for (var i = 0; i < count; i++, bit += mpeg1 ? 59 : 63) {
        final index = side + bit ~/ 8;
        final shift = 8 - bit % 8;
        final word = (data[index] << 8) | data[index + 1];
        final gain = (word >> shift) & 255;
        if (levels != null) {
          if (gain > peak) peak = gain;
          continue;
        }
        final adjusted = (gain + steps).clamp(0, 255);
        final updated = (word & ~(255 << shift)) | (adjusted << shift);
        data[index] = updated >> 8;
        data[index + 1] = updated & 255;
      }
      levels?.addByte(peak);
    }
    frames++;
    offset += size;
  }
  if (frames < 2) throw invalid;
  return frameMs;
}
