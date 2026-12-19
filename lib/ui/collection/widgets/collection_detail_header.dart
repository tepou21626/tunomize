import 'package:provider/provider.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'package:tunomize/ui/core/desktop_hover.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/core/album_edit_action_widget.dart';
import 'package:tunomize/ui/core/artist_edit_action_widget.dart';

class CollectionDetailHeader extends StatelessWidget {
  const CollectionDetailHeader({
    super.key,
    required this.name,
    required this.isArtist,
    required this.artwork,
    required this.songs,
    required this.onBack,
    required this.onEdit,
  }) : isPlaylist = false;

  const CollectionDetailHeader.playlist({
    super.key,
    required this.name,
    required this.artwork,
    required this.songs,
    required this.onBack,
    this.onEdit,
  }) : isArtist = false,
       isPlaylist = true;

  final String name;
  final bool isArtist;
  final bool isPlaylist;
  final Widget artwork;
  final List<Track> songs;
  final VoidCallback onBack;
  final VoidCallback? onEdit;

  Widget _editable(Widget child) {
    if (isPlaylist) {
      if (onEdit == null) return child;
      return Tooltip(
        message: 'Edit playlist artwork',
        child: InkWell(
          onTap: onEdit,
          child: DesktopHover(child: child),
        ),
      );
    }
    return isArtist
        ? ArtistEditActionWidget(artistName: name, child: child)
        : AlbumEditActionWidget(albumName: name, child: child);
  }

  String get _summary {
    final total = songs.fold(Duration.zero, (sum, song) => sum + song.duration);
    final hours = total.inHours;
    final minutes = total.inMinutes.remainder(60);
    return [
      '${songs.length} ${songs.length == 1 ? 'song' : 'songs'}',
      if (hours > 0)
        '$hours hr $minutes min'
      else if (minutes > 0)
        '$minutes min'
      else if (total.inSeconds > 0)
        '${total.inSeconds} sec',
    ].join('  ·  ');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = isArtist ? colors.primary : colors.tertiary;
    final summary = _summary;
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.crossAxisExtent;
        final compact = constraints.viewportMainAxisExtent < 240;
        final narrow = width < 520;
        final size = compact ? 100.0 : (width * .26).clamp(96.0, 212.0);
        final radius = BorderRadius.circular(isArtist ? size / 2 : size * .1);
        final gap = narrow ? 12.0 : 28.0;
        return SliverToBoxAdapter(
          child: Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: EdgeInsets.symmetric(
              horizontal: narrow ? 6 : 16,
              vertical: compact ? 10 : gap,
            ),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color.alphaBlend(
                    accent.withValues(alpha: .22),
                    colors.surface,
                  ),
                  colors.surfaceContainer,
                  Color.alphaBlend(
                    accent.withValues(alpha: .09),
                    colors.surface,
                  ),
                ],
              ),
            ),
            child: Row(
              children: [
                IconButton.filledTonal(
                  tooltip: isPlaylist
                      ? 'All playlists'
                      : isArtist
                      ? 'All artists'
                      : 'All albums',
                  onPressed: onBack,
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
                SizedBox(width: gap / 2),
                DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    boxShadow: [
                      BoxShadow(
                        color: colors.shadow.withValues(alpha: .2),
                        offset: const Offset(0, 6),
                        blurRadius: 16,
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: radius,
                    child: _editable(
                      SizedBox.square(dimension: size, child: artwork),
                    ),
                  ),
                ),
                SizedBox(width: gap),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isPlaylist
                            ? 'PLAYLIST'
                            : isArtist
                            ? 'ARTIST'
                            : 'ALBUM',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: accent,
                          letterSpacing: 2,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      SizedBox(height: compact ? 2 : 6),
                      _EditableName(
                        name: name,
                        accent: accent,
                        onEdit: onEdit,
                        style: theme.textTheme.headlineLarge!.copyWith(
                          fontSize: compact
                              ? 26
                              : (width * .052).clamp(24.0, 60.0),
                          height: 1.08,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -.8,
                        ),
                      ),
                      SizedBox(height: compact ? 4 : 10),
                      Text(
                        summary,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      SizedBox(height: compact ? 4 : 10),
                      Wrap(
                        spacing: 8,
                        children: [
                          IconButton.filled(
                            tooltip: 'Play',
                            icon: const Icon(
                              Icons.play_arrow_rounded,
                              size: 28,
                            ),
                            onPressed: songs.isEmpty
                                ? null
                                : () => context
                                      .read<CollectionViewModel>()
                                      .playCollection(songs, shuffled: false),
                          ),
                          IconButton.filledTonal(
                            tooltip: 'Play shuffled',
                            icon: const Icon(Icons.shuffle_rounded),
                            onPressed: songs.isEmpty
                                ? null
                                : () => context
                                      .read<CollectionViewModel>()
                                      .playCollection(songs, shuffled: true),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                SizedBox(width: gap),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _EditableName extends StatefulWidget {
  const _EditableName({
    required this.name,
    required this.style,
    required this.accent,
    required this.onEdit,
  });
  final String name;
  final TextStyle style;
  final Color accent;
  final VoidCallback? onEdit;

  @override
  State<_EditableName> createState() => _EditableNameState();
}

class _EditableNameState extends State<_EditableName> {
  bool hovered = false;

  @override
  Widget build(BuildContext context) {
    final duration = hoverDuration(context);
    if (widget.onEdit == null) {
      return Text(
        widget.name,
        style: widget.style,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      );
    }
    return Tooltip(
      message: 'Edit ${widget.name}',
      child: InkWell(
        mouseCursor: SystemMouseCursors.click,
        onTap: widget.onEdit,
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
              color: hovered
                  ? widget.accent
                  : Theme.of(context).colorScheme.onSurface,
            ),
            child: Text(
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
