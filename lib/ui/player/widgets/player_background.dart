import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:tunomize/ui/core/playback_motion.dart';

class PlayerBackground extends StatefulWidget {
  const PlayerBackground({super.key, required this.cover, required this.child});

  final Uint8List? cover;
  final Widget child;

  @override
  State<PlayerBackground> createState() => _PlayerBackgroundState();
}

class _PlayerBackgroundState extends State<PlayerBackground> {
  Color? _accent;
  Timer? _fallback;

  @override
  void initState() {
    super.initState();
    _update(widget.cover);
  }

  @override
  void didUpdateWidget(PlayerBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.cover != oldWidget.cover) _update(widget.cover);
  }

  Future<void> _update(Uint8List? cover) async {
    _fallback?.cancel();
    if (cover == null) {
      // Playback clears the old cover before reading the next file.
      if (_accent != null) {
        _fallback = Timer(const Duration(milliseconds: 250), () {
          setState(() => _accent = null);
        });
      }
      return;
    }
    Color? color;
    try {
      color = await _sampleCover(cover);
    } catch (_) {
      // A damaged image should leave the player usable.
    }
    if (mounted && identical(widget.cover, cover)) {
      setState(() => _accent = color);
    }
  }

  @override
  void dispose() {
    _fallback?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final accent = _accent;
    return AnimatedContainer(
      duration: motionDuration(context, 650),
      curve: Curves.easeInOut,
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      decoration: BoxDecoration(
        border: Border.all(
          color: (accent ?? colors.primary).withValues(alpha: .55),
          width: 1.5,
        ),
        gradient: LinearGradient(
          colors: accent == null
              ? [colors.primaryContainer, colors.secondaryContainer]
              : [
                  Color.lerp(colors.surface, accent, .32)!,
                  Color.lerp(colors.surface, accent, .13)!,
                ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .16),
            blurRadius: 22,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: widget.child,
    );
  }
}

Future<Color?> _sampleCover(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(
    bytes,
    targetWidth: 40,
    targetHeight: 40,
  );
  try {
    final image = (await codec.getNextFrame()).image;
    try {
      final pixels = await image.toByteData(
        format: ui.ImageByteFormat.rawStraightRgba,
      );
      if (pixels == null) return null;
      // Group nearby hues so a photo's many shades count towards one tint.
      final groups = List.generate(13, (_) => _Swatch());
      for (int i = 0; i < pixels.lengthInBytes; i += 4) {
        final alpha = pixels.getUint8(i + 3);
        if (alpha < 128) continue;
        final r = pixels.getUint8(i);
        final g = pixels.getUint8(i + 1);
        final b = pixels.getUint8(i + 2);
        final hsv = HSVColor.fromColor(Color.fromARGB(255, r, g, b));
        final neutral = hsv.saturation < .15 || hsv.value < .12;
        final group = groups[neutral ? 12 : (hsv.hue / 30).round() % 12];
        group.add(r, g, b, neutral ? .18 : 1 + hsv.saturation);
      }
      return groups.reduce((a, b) => a.weight >= b.weight ? a : b).color;
    } finally {
      image.dispose();
    }
  } finally {
    codec.dispose();
  }
}

class _Swatch {
  double weight = 0;
  int red = 0, green = 0, blue = 0, count = 0;

  void add(int r, int g, int b, double score) {
    count++;
    weight += score;
    red += r;
    green += g;
    blue += b;
  }

  Color? get color => count == 0
      ? null
      : Color.fromARGB(255, red ~/ count, green ~/ count, blue ~/ count);
}
