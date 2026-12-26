import 'package:tunomize/ui/core/overflow_label.dart';
import 'package:material_ui/material_ui.dart';
import 'desktop_hover.dart';
import 'playback_motion.dart';

/// Leaves taps to the enclosing row, tab or title action.
class HoverText extends StatefulWidget {
  const HoverText(
    this.text, {
    super.key,
    this.style,
    this.maxLines,
    this.overflow,
  });
  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;

  @override
  State<HoverText> createState() => _HoverTextState();
}

class _HoverTextState extends State<HoverText> {
  bool hovered = false;

  @override
  Widget build(BuildContext context) {
    final label = OverflowLabel(
      widget.text,
      style: widget.style,
      maxLines: widget.maxLines,
      overflow: widget.overflow,
    );
    if (windowsClickCursor == null) return label;
    return Align(
      widthFactor: 1,
      heightFactor: 1,
      alignment: AlignmentDirectional.centerStart,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => hovered = true),
        onExit: (_) => setState(() => hovered = false),
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: hovered ? 1.0 : 0.0),
          duration: motionDuration(context, hovered ? 200 : 260),
          curve: Curves.easeInOut,
          builder: (context, t, _) => CenterReveal(
            label: label,
            t: t,
            style: DefaultTextStyle.of(context).style.merge(widget.style),
          ),
        ),
      ),
    );
  }
}

class CenterReveal extends StatelessWidget {
  const CenterReveal({
    super.key,
    required this.label,
    required this.t,
    required this.style,
  });
  final Widget label;
  final double t;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return t == 0
        ? label
        : Stack(
            fit: StackFit.passthrough,
            alignment: Alignment.bottomCenter,
            children: [
              ShaderMask(
                blendMode: BlendMode.srcIn,
                shaderCallback: (bounds) {
                  final base = style.color ?? colors.onSurface;
                  final edge = (1 - t) / 2;
                  return LinearGradient(
                    colors: [base, colors.primary, colors.primary, base],
                    stops: [edge, edge, 1 - edge, 1 - edge],
                  ).createShader(bounds);
                },
                child: label,
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: FractionallySizedBox(
                  widthFactor: t,
                  child: Container(height: 1.5, color: colors.primary),
                ),
              ),
            ],
          );
  }
}
