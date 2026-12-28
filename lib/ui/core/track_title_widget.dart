import 'package:tunomize/ui/core/overflow_label.dart';
import 'package:tunomize/ui/core/hover_text.dart';
import 'desktop_hover.dart';
import 'current_track_highlight.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/core/edit_track_dialog_widget.dart';

class TrackTitleWidget extends StatefulWidget {
  const TrackTitleWidget({super.key, required this.track});

  final Track track;

  @override
  State<TrackTitleWidget> createState() => _TrackTitleWidgetState();
}

class _TrackTitleWidgetState extends State<TrackTitleWidget> {
  bool _isHovering = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final defaultStyle = CurrentTrackHighlight.isCurrent(context)
        ? theme.textTheme.titleMedium?.copyWith(
            color: theme.colorScheme.primary,
            fontWeight: FontWeight.w700,
          )
        : theme.textTheme.titleMedium;
    final hoverStyle = defaultStyle?.copyWith(
      color: Theme.of(context).colorScheme.primary,
      decoration: TextDecoration.underline,
    );

    return GestureDetector(
      onTap: () => showDialog<void>(
        context: context,
        builder: (_) => EditTrackDialogWidget(track: widget.track),
      ),
      behavior: HitTestBehavior.deferToChild,
      child: Align(
        alignment: Alignment.centerLeft,
        widthFactor: 1,
        heightFactor: 1,
        child: windowsClickCursor != null
            ? HoverText(
                widget.track.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: defaultStyle,
              )
            : MouseRegion(
                onEnter: (_) => setState(() => _isHovering = true),
                onExit: (_) => setState(() => _isHovering = false),
                cursor: SystemMouseCursors.click,
                child: OverflowLabel(
                  widget.track.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _isHovering ? hoverStyle : defaultStyle,
                ),
              ),
      ),
    );
  }
}
