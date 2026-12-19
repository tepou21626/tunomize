import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'playback_motion.dart';

WidgetStateMouseCursor? get windowsClickCursor =>
    defaultTargetPlatform == TargetPlatform.windows
    ? WidgetStateMouseCursor.clickable
    : null;

/// Paint above opaque artwork, where an InkWell highlight would be hidden.
class DesktopHover extends StatefulWidget {
  const DesktopHover({super.key, required this.child, this.radius = 12});

  final Widget child;
  final double radius;

  @override
  State<DesktopHover> createState() => _DesktopHoverState();
}

class _DesktopHoverState extends State<DesktopHover> {
  bool hovered = false;

  @override
  Widget build(BuildContext context) {
    if (windowsClickCursor == null) return widget.child;
    final accent = Theme.of(context).colorScheme.primary;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => hovered = true),
      onExit: (_) => setState(() => hovered = false),
      child: AnimatedContainer(
        duration: motionDuration(context, 140),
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
    );
  }
}
