import 'package:tunomize/ui/core/overflow_label.dart';
import 'package:material_ui/material_ui.dart';
import 'desktop_hover.dart';

class HoverTitle extends StatefulWidget {
  const HoverTitle({
    super.key,
    required this.tooltip,
    required this.name,
    required this.style,
    required this.accent,
    required this.onTap,
  });
  final String tooltip;
  final String name;
  final TextStyle style;
  final Color accent;
  final VoidCallback? onTap;

  @override
  State<HoverTitle> createState() => _HoverTitleState();
}

class _HoverTitleState extends State<HoverTitle> {
  bool hovered = false;

  @override
  Widget build(BuildContext context) {
    final duration = hoverDuration(context);
    if (widget.onTap == null) {
      return OverflowLabel(
        widget.name,
        style: widget.style,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      );
    }
    return Tooltip(
      message: widget.tooltip,
      child: InkWell(
        mouseCursor: SystemMouseCursors.click,
        onTap: widget.onTap,
        onHover: (value) => setState(() => hovered = value),
        hoverColor: Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: HoverPop(
          active: hovered,
          scale: 1.02,
          child: AnimatedDefaultTextStyle(
            duration: duration,
            curve: Curves.easeOut,
            style: widget.style.copyWith(
              color: hovered ? widget.accent : widget.style.color,
            ),
            child: OverflowLabel(
              widget.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ),
    );
  }
}
