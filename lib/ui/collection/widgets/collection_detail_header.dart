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
  });

  final String name;
  final bool isArtist;
  final Widget artwork;
  final List<Track> songs;
  final VoidCallback onBack;

  Widget _editable(Widget child) => isArtist
      ? ArtistEditActionWidget(artistName: name, child: child)
      : AlbumEditActionWidget(albumName: name, child: child);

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
                  tooltip: isArtist ? 'All artists' : 'All albums',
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
                        isArtist ? 'ARTIST' : 'ALBUM',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: accent,
                          letterSpacing: 2,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      SizedBox(height: compact ? 2 : 6),
                      _editable(
                        Text(
                          name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.headlineLarge?.copyWith(
                            fontSize: compact
                                ? 26
                                : (width * .052).clamp(24.0, 60.0),
                            height: 1.08,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -.8,
                          ),
                        ),
                      ),
                      SizedBox(height: compact ? 4 : 10),
                      Text(
                        summary,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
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
