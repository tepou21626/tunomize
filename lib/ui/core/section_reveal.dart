import 'package:material_ui/material_ui.dart';
import 'playback_motion.dart';

/// A single timeline keeps newly scrolled-in items from replaying the entrance.
class SectionReveal extends StatefulWidget {
  const SectionReveal({super.key, required this.builder});
  final Widget Function(Widget Function(int, Widget) reveal) builder;

  @override
  State<SectionReveal> createState() => _SectionRevealState();
}

class _SectionRevealState extends State<SectionReveal>
    with SingleTickerProviderStateMixin {
  late final _timeline = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (motionDuration(context) == Duration.zero) {
      _timeline.value = 1;
    } else if (_timeline.isDismissed) {
      _timeline.duration = motionDuration(context, 420);
      _timeline.forward();
    }
  }

  @override
  void dispose() {
    _timeline.dispose();
    super.dispose();
  }

  Widget _reveal(int index, Widget child) {
    final start = index.clamp(0, 5) * .065;
    final progress = _timeline.drive(
      CurveTween(
        curve: Interval(start, start + .675, curve: Curves.easeOutCubic),
      ),
    );
    return FadeTransition(
      opacity: progress,
      child: AnimatedBuilder(
        animation: progress,
        child: child,
        builder: (_, child) => Transform.translate(
          offset: Offset(0, 14 * (1 - progress.value)),
          child: child,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => widget.builder(_reveal);
}
