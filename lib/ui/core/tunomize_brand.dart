import 'package:material_ui/material_ui.dart';

class TunomizeBrand extends StatelessWidget {
  const TunomizeBrand(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CustomPaint(
          size: const Size.square(36),
          painter: TunomizeLogo(
            colors.primary,
            colors.secondary,
            colors.onPrimary,
          ),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: colors.onSurface,
              fontSize: 22,
              letterSpacing: -.8,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }
}

/// A T with a note head and two equalizer bars.
class TunomizeLogo extends CustomPainter {
  const TunomizeLogo(this.start, this.end, this.ink, {this.rounded = true});
  final Color start, end, ink;
  final bool rounded;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    const bounds = Rect.fromLTWH(0, 0, 100, 100);
    canvas.drawRRect(
      RRect.fromRectAndRadius(bounds, Radius.circular(rounded ? 28 : 0)),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [start, end],
        ).createShader(bounds),
    );
    final pen = Paint()
      ..color = ink
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 12;
    canvas.drawLine(const Offset(26, 34), const Offset(74, 24), pen);
    canvas.drawLine(const Offset(49, 30), const Offset(49, 66), pen);
    canvas.drawOval(const Rect.fromLTWH(24, 56, 31, 23), pen);
    pen.strokeWidth = 8;
    canvas.drawLine(const Offset(66, 45), const Offset(66, 68), pen);
    canvas.drawLine(const Offset(79, 50), const Offset(79, 59), pen);
    canvas.restore();
  }

  @override
  bool shouldRepaint(TunomizeLogo old) =>
      start != old.start ||
      end != old.end ||
      ink != old.ink ||
      rounded != old.rounded;
}
