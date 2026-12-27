import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'playback_motion.dart';
import 'package:tunomize/data/services/options.dart';

class OutlineSweep extends StatelessWidget {
  const OutlineSweep({
    super.key,
    required this.active,
    required this.radius,
    required this.width,
    required this.child,
  });
  final bool active;
  final double radius;
  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final animate =
        Option.motion.value >= 2 && !MediaQuery.disableAnimationsOf(context);
    return Stack(
      fit: StackFit.passthrough,
      children: [
        child,
        if (active && animate)
          Positioned.fill(
            child: IgnorePointer(
              child: PlaybackCanvas(
                playing: true,
                randomStart: true,
                period: const Duration(milliseconds: 1800),
                painter: (phase) => _Sweep(phase, radius, width),
              ),
            ),
          ),
      ],
    );
  }
}

class _Sweep extends CustomPainter {
  _Sweep(this.phase, this.radius, this.width) : super(repaint: phase);
  final Animation<double> phase;
  final double radius, width;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.shortestSide <= width) return;
    final rect = (Offset.zero & size).deflate(width / 2);
    final edge = RRect.fromRectAndRadius(
      rect,
      Radius.circular(radius - width / 2),
    );
    final metric = (Path()..addRRect(edge)).computeMetrics().first;
    final length = metric.length;
    final step = math.min(120.0, length * .22) / 32;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;
    final t = phase.value;
    // Follow the perimeter at constant speed, including on wide song rows.
    for (var i = 0; i < 32; i++) {
      final start = (length * t - i * step) % length;
      paint.color = Colors.white.withValues(alpha: .85 * (1 - i / 32));
      canvas.drawPath(metric.extractPath(start, start + step), paint);
      if (start + step > length) {
        canvas.drawPath(metric.extractPath(0, start + step - length), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_Sweep old) =>
      phase != old.phase || radius != old.radius || width != old.width;
}
