import 'dart:async';
import 'package:tunomize/data/services/options.dart';
import 'dart:typed_data';
import 'package:tunomize/ui/core/album_accent.dart';

import 'package:material_ui/material_ui.dart';
import 'package:tunomize/ui/core/playback_motion.dart';

class PlayerBackground extends StatefulWidget {
  const PlayerBackground({
    super.key,
    this.collapsed = false,
    required this.cover,
    required this.child,
  });

  final bool collapsed;
  final Uint8List? cover;
  final Widget child;

  @override
  State<PlayerBackground> createState() => _PlayerBackgroundState();
}

class _PlayerBackgroundState extends State<PlayerBackground> {
  bool _hovered = false;
  Color? _accent;
  Timer? _fallback;

  @override
  void initState() {
    super.initState();
    _update(widget.cover);
  }

  @override
  void didUpdateWidget(PlayerBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.cover != oldWidget.cover) _update(widget.cover);
  }

  Future<void> _update(Uint8List? cover) async {
    _fallback?.cancel();
    if (cover == null) {
      // Playback clears the old cover before reading the next file.
      if (_accent != null) {
        _fallback = Timer(const Duration(milliseconds: 250), () {
          setState(() => _accent = null);
        });
      }
      return;
    }
    final color = await coverColor(cover);
    if (mounted && identical(widget.cover, cover)) {
      setState(() => _accent = color);
    }
  }

  @override
  void dispose() {
    _fallback?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final accent = _accent;
    final translucent = Option.translucent.enabled;
    final start = accent == null
        ? colors.primaryContainer
        : Color.lerp(colors.surface, accent, .32)!;
    final end = accent == null
        ? colors.secondaryContainer
        : Color.lerp(colors.surface, accent, .13)!;
    return Padding(
      padding: widget.collapsed
          ? const EdgeInsets.fromLTRB(10, 4, 10, 8)
          : EdgeInsets.zero,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: widget.collapsed && _hovered ? 1.0 : 0.0),
          duration: motionDuration(context, 180),
          curve: Curves.easeOutCubic,
          child: widget.child,
          builder: (context, t, child) => AnimatedContainer(
            duration: motionDuration(context, 650),
            curve: Curves.easeInOut,
            width: double.infinity,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: widget.collapsed
                  ? BorderRadius.circular(Option.corners.value.toDouble())
                  : null,
              gradient: LinearGradient(
                colors: [
                  start.withValues(alpha: translucent ? .76 : 1),
                  end.withValues(alpha: translucent ? .62 : 1),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: .07),
                  blurRadius: 22,
                  offset: const Offset(0, 7),
                ),
              ],
            ),
            child: ColoredBox(
              color: Colors.white.withValues(alpha: .09 * t),
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 4 * t),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
