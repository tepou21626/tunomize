import 'package:material_ui/material_ui.dart';
import 'playback_motion.dart';

/// Animates only the changing content, leaving persistent controls in place.
class NavigationSwitcher extends StatelessWidget {
  const NavigationSwitcher({
    super.key,
    required this.child,
    this.animate = true,
  });

  final Widget child;
  final bool animate;

  static Widget _transition(Widget child, Animation<double> animation) {
    return FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, .035),
          end: Offset.zero,
        ).animate(animation),
        child: ScaleTransition(
          scale: Tween(begin: .98, end: 1.0).animate(animation),
          child: child,
        ),
      ),
    );
  }

  static Widget _layout(Widget? current, List<Widget> previous) => Stack(
    fit: StackFit.expand,
    children: [
      for (final page in previous)
        ExcludeSemantics(child: IgnorePointer(child: page)),
      ?current,
    ],
  );

  @override
  Widget build(BuildContext context) => !animate
      ? child
      : ClipRect(
          child: AnimatedSwitcher(
            duration: motionDuration(context, 320),
            reverseDuration: motionDuration(context, 160),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeIn,
            transitionBuilder: _transition,
            layoutBuilder: _layout,
            child: child,
          ),
        );
}
