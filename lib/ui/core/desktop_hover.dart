import 'outline_sweep.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'playback_motion.dart';

WidgetStateMouseCursor? get windowsClickCursor =>
    defaultTargetPlatform == TargetPlatform.windows
    ? WidgetStateMouseCursor.clickable
    : null;

Duration hoverDuration(BuildContext context) => motionDuration(context, 160);

/// Paint above opaque artwork, where an InkWell highlight would be hidden.
class DesktopHover extends StatefulWidget {
  const DesktopHover({
    super.key,
    required this.child,
    this.radius = 12,
    this.overlay = true,
    this.scale = 1.04,
  });

  const DesktopHover.item({super.key, required this.child})
    : overlay = false,
      scale = 1.01,
      radius = 0;

  final Widget child;
  final double radius;
  final bool overlay;
  final double scale;

  @override
  State<DesktopHover> createState() => _DesktopHoverState();
}

class _DesktopHoverState extends State<DesktopHover> {
  bool hovered = false;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => hovered = true),
      onExit: (_) => setState(() => hovered = false),
      child: HoverPop(
        active: hovered,
        scale: widget.scale,
        child: widget.overlay
            ? OutlineSweep(
                active: hovered,
                radius: widget.radius,
                width: 1.5,
                child: AnimatedContainer(
                  duration: hoverDuration(context),
                  curve: Curves.easeOut,
                  foregroundDecoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(widget.radius),
                    color: accent.withValues(alpha: hovered ? .07 : 0),
                    border: Border.all(
                      color: accent.withValues(alpha: hovered ? .68 : 0),
                      width: 1.5,
                    ),
                  ),
                  child: widget.child,
                ),
              )
            : widget.child,
      ),
    );
  }
}

class HoverPop extends StatelessWidget {
  const HoverPop({
    super.key,
    required this.active,
    required this.child,
    this.scale = 1.01,
  });

  final bool active;
  final double scale;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: active ? 1.0 : 0.0),
    duration: hoverDuration(context),
    curve: Curves.easeOutCubic,
    child: child,
    builder: (context, t, child) => Transform.translate(
      offset: Offset(0, -2 * t),
      transformHitTests: false,
      child: Transform.scale(
        scale: 1 + (scale - 1) * t,
        transformHitTests: false,
        child: child,
      ),
    ),
  );
}
