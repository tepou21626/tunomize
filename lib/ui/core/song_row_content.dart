import 'package:tunomize/ui/core/ui_metrics.dart';
import 'package:tunomize/ui/core/current_track_highlight.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tunomize/ui/core/desktop_hover.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/ui/collection/widgets/collection_screen.dart';
import 'package:tunomize/ui/player/widgets/player_metadata.dart';

/// Keep the same geometry while replacing lightweight previews with controls.
class SongRowContent extends StatelessWidget {
  const SongRowContent({
    super.key,
    required this.track,
    this.leading,
    this.title,
    this.trailing,
    this.showYear = false,
    this.preview = false,
    this.position,
    this.reorderable = false,
  });

  final Track track;
  final Widget? leading;
  final Widget? title;
  final Widget? trailing;
  final bool showYear;
  final bool preview;
  final int? position;
  final bool reorderable;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final row = Container(
      constraints: BoxConstraints(minHeight: UiMetrics.artwork + 10),
      padding: const EdgeInsetsDirectional.only(start: 7, end: 6),
      child: Row(
        children: [
          leading ??
              Icon(
                Icons.music_note_rounded,
                size: UiMetrics.artwork,
                color: theme.colorScheme.primary,
              ),
          const SizedBox(width: UiMetrics.gap),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                title ??
                    Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium,
                    ),
                const SizedBox(height: 4),
                SongMetadata(
                  track: track,
                  preview: preview,
                  showYear: showYear,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (position == null)
            // Reserve the Windows hover action before the pointer enters.
            SizedBox(
              width:
                  (windowsClickCursor == null ? 2 : 3) *
                  kMinInteractiveDimension,
              child: trailing,
            )
          else ...[
            ?trailing,
            const SizedBox(width: 4),
            ReorderableDragStartListener(
              enabled: reorderable,
              index: position! - 1,
              child: MouseRegion(
                cursor: reorderable
                    ? SystemMouseCursors.click
                    : MouseCursor.defer,
                child: Container(
                  constraints: const BoxConstraints(minWidth: 32),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: colors.secondaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '$position',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: colors.onSecondaryContainer,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (reorderable)
                        Icon(
                          Icons.drag_handle_rounded,
                          size: 18,
                          color: colors.onSecondaryContainer,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
    return CurrentTrackHighlight(track: track, child: row);
  }
}

class SongMetadata extends StatelessWidget {
  const SongMetadata({
    super.key,
    required this.track,
    this.preview = false,
    this.showYear = false,
    this.textStyle,
  });
  final Track track;
  final bool preview, showYear;
  final TextStyle? textStyle;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style =
        textStyle ??
        theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        );
    final album = track.album;
    final artist = showYear
        ? '${track.year?.year ?? "Unknown"} \u00b7 ${track.artist}'
        : track.artist;
    Widget link(String label, int tab, String name) {
      if (preview) {
        // Keep fast-scroll previews lightweight.
        return Text(
          label,
          style: style,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        );
      }
      return PlayerLink(
        label,
        style: style,
        albumTrack: tab == 2 ? track : null,
        popOnHover: theme.platform == TargetPlatform.windows,
        onTap: () => context.read<OpenCollection>()(tab, name),
      );
    }

    if (album == null || album.trim().isEmpty) {
      return link(artist, 1, track.artist);
    }
    return Row(
      children: [
        Flexible(flex: showYear ? 3 : 2, child: link(artist, 1, track.artist)),
        Text(' \u00b7 ', style: style),
        Flexible(flex: 2, child: link(album, 2, album)),
      ],
    );
  }
}
