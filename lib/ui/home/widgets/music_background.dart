import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/data/services/studio_preview.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/core/playback_motion.dart';
import 'package:tunomize/ui/player/player_view_model.dart';

class MusicBackground extends StatelessWidget {
  const MusicBackground({super.key, this.preview});

  final StudioPreview? preview;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final status = context.select(
      (PlayerViewModel player) => player.selectedTrackStatus,
    );
    return IgnorePointer(
      child: ListenableBuilder(
        listenable: Listenable.merge([status, preview]),
        builder: (context, _) => PlaybackCanvas(
          playing: status.value == TrackStatus.PLAYING ||
              (preview?.active ?? false),
          period: const Duration(seconds: 28),
          painter: (phase) => _MusicPainter(phase, colors),
        ),
      ),
    );
  }
}

class _MusicPainter extends CustomPainter {
  _MusicPainter(this.phase, this.colors) : super(repaint: phase);

  final Animation<double> phase;
  final ColorScheme colors;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final bounds = Offset.zero & size;
    final t = phase.value * 2 * math.pi;
    final dark = colors.brightness == Brightness.dark;
    final paint = Paint();
    canvas.drawRect(
      bounds,
      paint..color = Color.lerp(colors.surface, colors.primary, .1)!,
    );

    // Elliptical gradients keep the colour distribution similar in portrait and landscape.
    void glow(Color color, double x, double y) {
      final area = Rect.fromCenter(
        center: Offset(size.width * x, size.height * y),
        width: size.width * 1.55,
        height: size.height * 1.55,
      );
      canvas.save();
      canvas.translate(area.center.dx, area.center.dy);
      canvas.scale(area.width / 2, area.height / 2);
      paint.shader = RadialGradient(
        colors: [
          color.withValues(alpha: dark ? .44 : .37),
          color.withValues(alpha: 0),
        ],
      ).createShader(const Rect.fromLTRB(-1, -1, 1, 1));
      canvas.drawCircle(Offset.zero, 1, paint);
      canvas.restore();
    }

    canvas.save();
    canvas.clipRect(bounds);
    glow(colors.primary, .18 + .25 * math.sin(t), .22 + .26 * math.cos(t));
    glow(colors.tertiary, .82 + .18 * math.cos(t), .28 + .27 * math.sin(t));
    glow(
      colors.secondary,
      .48 + .42 * math.cos(t),
      .89 + .13 * math.sin(2 * t),
    );

    paint.shader = LinearGradient(
      colors: [
        colors.secondary.withValues(alpha: .12),
        colors.primary.withValues(alpha: .065),
        colors.tertiary.withValues(alpha: .12),
      ],
    ).createShader(bounds);
    final w = size.width, h = size.height;
    for (var i = 0; i < 3; i++) {
      final angle = t + i * .65;
      final left = h * (.62 + .19 * math.sin(angle));
      final right = h * (.49 + .18 * math.cos(angle));
      final bend = h * (.36 + .16 * math.sin(2 * angle));
      final ribbon = Path()
        ..moveTo(0, left)
        ..cubicTo(w * .38, left - bend, w * .65, right + bend, w, right)
        ..lineTo(w, right + h * .12)
        ..cubicTo(
          w * .65,
          right + bend,
          w * .38,
          left - bend + h * .22,
          0,
          left + h * .08,
        )
        ..close();
      canvas.drawPath(ribbon, paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MusicPainter old) =>
      colors != old.colors || phase != old.phase;
}
