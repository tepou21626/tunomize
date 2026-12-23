import 'package:tunomize/data/services/studio_preview.dart';
import 'music_canvas.dart';
import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';

/// A flowing accent behind the brand and the drawer title.
class BrandSurface extends StatelessWidget {
  const BrandSurface({super.key, this.child, this.preview});
  final StudioPreview? preview;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(
          child: MusicCanvas(
            preview: preview,
            period: _Waveform.period,
            painter: (phase) => _Waveform(colors, phase),
          ),
        ),
        child ?? const SizedBox.expand(),
      ],
    );
  }
}

class _Waveform extends CustomPainter {
  _Waveform(this.colors, this.phase) : super(repaint: phase);
  final ColorScheme colors;
  final Animation<double> phase;

  // The clock only advances during playback. Randomize once per session so
  // repainting or switching themes never reshuffles a paused frame.
  static const period = Duration(hours: 12);
  static final _samples = _randomSamples();
  static List<double> _randomSamples() {
    final random = math.Random();
    return List.generate(
      8192,
      (_) => random.nextDouble() * 2 - 1,
      growable: false,
    );
  }

  // Smoothly join random targets. Each channel starts at a different point
  // and completes a whole number of turns, including at the clock boundary.
  double _drift(int offset, [int rate = 1]) {
    final cursor = phase.value * _samples.length * rate + offset;
    final i = cursor.floor();
    final f = cursor - i;
    final smooth = f * f * (3 - 2 * f);
    final a = _samples[i % _samples.length];
    return a + (_samples[(i + 1) % _samples.length] - a) * smooth;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final area = Offset.zero & size;
    final dark = colors.brightness == Brightness.dark;
    final base = colors.surfaceContainerLow;
    final primary = colors.primary, accent = colors.tertiary;
    final brush = Paint();
    brush.shader = LinearGradient(
      colors: [
        base,
        Color.lerp(base, colors.primaryContainer, .52)!,
        Color.lerp(base, colors.tertiaryContainer, .42)!,
      ],
      stops: [0, .58 + .12 * _drift(0), 1],
    ).createShader(area);
    canvas.drawRect(area, brush);

    final w = math.min(size.width * .60, 640.0);
    final h = size.height;
    final bounds = Rect.fromLTWH(size.width - w, 0, w, h);
    canvas.save();
    canvas.clipRect(bounds);
    canvas.translate(bounds.left, 0);
    final band = Rect.fromLTWH(0, 0, w, h);
    void glow(double x, double y, Color color) {
      canvas.save();
      canvas.translate(w * x, h * y);
      canvas.scale(w * .36, h * 1.12);
      brush.shader = RadialGradient(
        colors: [
          color.withValues(alpha: dark ? 0.21 : .14),
          color.withValues(alpha: 0),
        ],
      ).createShader(const Rect.fromLTRB(-1, -1, 1, 1));
      canvas.drawCircle(Offset.zero, 1, brush);
      canvas.restore();
    }

    glow(.47 + .10 * _drift(107), .43 + .34 * _drift(235), primary);
    glow(.72 + .08 * _drift(312), .60 + .33 * _drift(714), accent);

    // A moving crest and a slower counter-wave form a twisting ribbon.
    final clock = phase.value * 2 * math.pi;
    final a = clock * 4159 + _drift(31, 2) * .84;
    final b = clock * 2713 + _drift(129) * 1.2;
    final lift = .21 + .07 * _drift(48, 2);
    final spread = .14 + .055 * _drift(93);
    final frequency = 9.8 + 1.6 * _drift(36);
    final center = .51 + .055 * _drift(719, 2);
    final tint = Color.lerp(primary, accent, .5 + .35 * _drift(91))!;
    final steps = (w / 3).ceil().clamp(60, 160);
    final mid = List<double>.filled(steps + 1, 0);
    final twist = List<double>.filled(steps + 1, 0);
    for (var i = 0; i <= steps; i++) {
      final x = i / steps;
      mid[i] =
          center +
          lift * math.sin(frequency * x - a) +
          .083 * math.cos(15 * x + b);
      twist[i] = spread * math.cos(8 * x + b) + .04 * math.sin(14 * x - a);
    }

    final shine = .54 + .18 * math.sin(clock * 5399 + _drift(89));
    Shader ink(double opacity) => LinearGradient(
      colors: [
        primary.withValues(alpha: 0),
        primary.withValues(alpha: opacity * .68),
        tint.withValues(alpha: opacity),
        accent.withValues(alpha: opacity * .74),
        accent.withValues(alpha: 0),
      ],
      stops: [0, .30, shine, .78, .99],
    ).createShader(band);
    // Ease the tallest peaks toward the edge instead of clipping them.
    double y(int i, double depth) {
      final v = mid[i] + depth * twist[i] - .5;
      return h * (.5 + v / math.sqrt(1 + 3 * v * v));
    }

    final silk = Path()..moveTo(0, y(0, -1));
    for (var i = 1; i <= steps; i++) {
      silk.lineTo(w * i / steps, y(i, -1));
    }
    for (var i = steps; i >= 0; i--) {
      silk.lineTo(w * i / steps, y(i, 1));
    }
    silk.close();
    brush.shader = ink(.12);
    canvas.drawPath(silk, brush);

    // A narrow glint travels along one rim at its own pace.
    final glint = .53 + .27 * math.sin(clock * 3533 + _drift(556));
    final rim = LinearGradient(
      colors: [
        primary.withValues(alpha: 0),
        primary.withValues(alpha: .55),
        (dark ? Colors.white : primary).withValues(alpha: .96),
        accent.withValues(alpha: .64),
        accent.withValues(alpha: 0),
      ],
      stops: [0, glint - .12, glint, glint + .12, 1],
    ).createShader(band);
    final fine = ink(dark ? 0.32 : .25);
    final edge = ink(dark ? 0.78 : .62);
    brush.style = PaintingStyle.stroke;
    for (var line = 0; line <= 6; line++) {
      final depth = line / 3 - 1;
      final strand = Path()..moveTo(0, y(0, depth));
      for (var i = 1; i <= steps; i++) {
        strand.lineTo(w * i / steps, y(i, depth));
      }
      brush.shader = line == 0
          ? rim
          : line == 6
          ? edge
          : fine;
      brush.strokeWidth = line == 0 ? 1.7 : 1;
      canvas.drawPath(strand, brush);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Waveform old) =>
      colors != old.colors || phase != old.phase;
}
