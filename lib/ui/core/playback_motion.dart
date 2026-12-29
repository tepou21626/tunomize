import 'package:tunomize/data/services/options.dart';
import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';

Duration motionDuration(BuildContext context, [int ms = 260]) =>
    !Option.motion.enabled || MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : Duration(
        milliseconds: (ms * [0, 0.75, 1, 0.45][Option.motion.value]).round(),
      );

class PlaybackWave extends StatelessWidget {
  const PlaybackWave({super.key, required this.playing, required this.color});
  final bool playing;
  final Color color;

  @override
  Widget build(BuildContext context) => PlaybackCanvas(
    playing: playing,
    period: const Duration(seconds: 2),
    painter: (phase) => _Bars(phase, color),
  );
}

/// Freezes at the current frame when paused, without rebuilding the UI on ticks.
class PlaybackCanvas extends StatefulWidget {
  const PlaybackCanvas({
    super.key,
    required this.playing,
    required this.period,
    this.randomStart = false,
    required this.painter,
  });
  final bool playing;
  final Duration period;
  final bool randomStart;
  final CustomPainter Function(Animation<double>) painter;

  @override
  State<PlaybackCanvas> createState() => _PlaybackCanvasState();
}

class _PlaybackCanvasState extends State<PlaybackCanvas>
    with SingleTickerProviderStateMixin {
  late final _phase = AnimationController(
    vsync: this,
    duration: widget.period,
    value: widget.randomStart ? math.Random().nextDouble() : 0.0,
  );

  void _sync() {
    final animate =
        Option.motion.value >= 2 &&
        widget.playing &&
        !MediaQuery.disableAnimationsOf(context);
    if (animate && !_phase.isAnimating) {
      _phase.repeat(
        period: Option.motion.value == 3 ? widget.period ~/ 2 : widget.period,
      );
    }
    if (!animate) _phase.stop();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(PlaybackCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.period != widget.period) {
      _phase.stop();
      _phase.duration = widget.period;
    }
    _sync();
  }

  @override
  void dispose() {
    _phase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      RepaintBoundary(child: CustomPaint(painter: widget.painter(_phase)));
}

class _Bars extends CustomPainter {
  _Bars(this.phase, this.color) : super(repaint: phase);
  final Animation<double> phase;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final count = math.max(4, size.width ~/ 7);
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
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: playing ? 1.0 : 0.0),
    duration: motionDuration(context, 200),
    curve: Curves.easeOutCubic,
    builder: (_, progress, _) => AnimatedIcon(
      icon: AnimatedIcons.play_pause,
      progress: AlwaysStoppedAnimation(progress),
    ),
  );
}

class ModeIcon extends StatelessWidget {
  const ModeIcon(this.icon, this.active, {super.key});
  final IconData icon;
  final bool active;
  @override
  Widget build(BuildContext context) => AnimatedRotation(
    turns: active ? 1 : 0,
    curve: Curves.easeOutCubic,
    duration: motionDuration(context, 240),
    child: Icon(icon),
  );
}

class LikeIcon extends StatelessWidget {
  const LikeIcon(this.liked, {super.key});
  final bool liked;
  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: motionDuration(context, 240),
    switchInCurve: Curves.easeOutBack,
    transitionBuilder: (child, animation) =>
        ScaleTransition(scale: animation, child: child),
    child: Icon(
      liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
      key: ValueKey(liked),
      color: liked
          ? (Theme.of(context).brightness == Brightness.dark
                ? const Color(0xFFFF91AE)
                : const Color(0xFFB51C50))
          : null,
    ),
  );
}
