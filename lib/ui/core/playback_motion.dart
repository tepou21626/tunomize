import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';

Duration motionDuration(BuildContext context, [int ms = 260]) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : Duration(milliseconds: ms);

class PlaybackWave extends StatefulWidget {
  const PlaybackWave({super.key, required this.playing, required this.color});
  final bool playing;
  final Color color;

  @override
  State<PlaybackWave> createState() => _PlaybackWaveState();
}

class _PlaybackWaveState extends State<PlaybackWave>
    with SingleTickerProviderStateMixin {
  late final _phase = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 2),
  );

  void _sync() {
    final animate = widget.playing && !MediaQuery.disableAnimationsOf(context);
    if (animate && !_phase.isAnimating) _phase.repeat();
    if (!animate) _phase.stop();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(PlaybackWave oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playing != widget.playing) _sync();
  }

  @override
  void dispose() {
    _phase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      RepaintBoundary(child: CustomPaint(painter: _Bars(_phase, widget.color)));
}

class _Bars extends CustomPainter {
  _Bars(this.phase, this.color) : super(repaint: phase);
  final Animation<double> phase;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final count = math.max(5, size.width ~/ 7);
    final step = size.width / count;
    final paint = Paint()
      ..color = color
      ..strokeCap = StrokeCap.round
      ..strokeWidth = step * .55;
    final t = phase.value * math.pi * 2;
    final center = size.height / 2;
    for (var i = 0; i < count; i++) {
      final x = step * (i + .5);
      final h =
          center *
          (.48 +
              .24 * math.sin(i * 1.7 + 3 * t) +
              .18 * math.sin(i * .42 - 2 * t));
      canvas.drawLine(Offset(x, center - h), Offset(x, center + h), paint);
    }
  }

  @override
  bool shouldRepaint(_Bars oldDelegate) =>
      color != oldDelegate.color || phase != oldDelegate.phase;
}

class PlaybackIcon extends StatelessWidget {
  const PlaybackIcon({super.key, required this.playing});
  final bool playing;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: motionDuration(context, 180),
    transitionBuilder: (child, animation) =>
        ScaleTransition(scale: animation, child: child),
    child: Icon(
      playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
      key: ValueKey(playing),
    ),
  );
}
