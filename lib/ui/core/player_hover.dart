import 'package:tunomize/ui/core/overflow_label.dart';
import 'package:material_ui/material_ui.dart';
import 'hover_text.dart';
import 'playback_motion.dart';

class CoverPop extends StatelessWidget {
  const CoverPop({super.key, required this.hovered, required this.child});
  final bool hovered;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: hovered ? 1.0 : 0.0),
      duration: motionDuration(context, hovered ? 200 : 260),
      curve: Curves.easeOutCubic,
      child: child,
      builder: (context, t, child) => Transform.translate(
        offset: Offset(0, -t),
        transformHitTests: false,
        child: Transform.scale(
          scale: 1 + .07 * t,
          transformHitTests: false,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              boxShadow: t == 0
                  ? null
                  : [
                      BoxShadow(
                        color: accent.withValues(alpha: .28 * t),
                        blurRadius: 10 * t,
                        offset: Offset(0, 3 * t),
                      ),
                    ],
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class AnimatedLinkLabel extends StatelessWidget {
  const AnimatedLinkLabel(
    this.text, {
    super.key,
    required this.active,
    required this.pop,
    this.textStyle,
  });
  final String text;
  final bool active, pop;
  final TextStyle? textStyle;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final style = DefaultTextStyle.of(context).style.merge(textStyle);
    final weight = style.fontWeight ?? FontWeight.normal;
    final hoverWeight = FontWeight((weight.value + 200).clamp(100, 900));

    return TweenAnimationBuilder<double>(
      tween: Tween(end: active ? 1.0 : 0.0),
      duration: motionDuration(
        context,
        pop ? (active ? 200 : 260) : (active ? 495 : 765),
      ),
      curve: pop ? Curves.easeInOut : Curves.easeOutQuad,
      builder: (context, t, _) {
        final color = Color.lerp(
          Color.lerp(style.color ?? colors.onSurface, colors.tertiary, t),
          Color.lerp(colors.tertiary, colors.primary, t),
          t,
        );
        final label = OverflowLabel(
          text,
          style: style.copyWith(
            color: color,
            shadows: pop && t > 0
                ? [
                    Shadow(
                      color: colors.primary.withValues(alpha: .28 * t),
                      blurRadius: 6 * t,
                      offset: Offset(0, 2 * t),
                    ),
                  ]
                : style.shadows,
            fontWeight: FontWeight.lerp(weight, hoverWeight, t),
            decoration: TextDecoration.none,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        );
        if (!pop) return label;
        // Leave space for the painted scale on long labels.
        const growth = .07;
        return LayoutBuilder(
          builder: (context, constraints) {
            return ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: constraints.maxWidth / (1 + growth),
              ),
              child: Transform.translate(
                offset: Offset(0, -t),
                transformHitTests: false,
                child: Transform.scale(
                  scale: 1 + growth * t,
                  alignment: Alignment.centerLeft,
                  transformHitTests: false,
                  child: CenterReveal(label: label, t: t, style: style),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
