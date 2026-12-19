import 'package:tunomize/ui/playlists/widgets/playlists_screen.dart';
import 'package:tunomize/ui/core/desktop_hover.dart';
import 'package:tunomize/ui/core/playback_motion.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'package:tunomize/ui/core/edit_track_dialog_widget.dart';
import 'package:tunomize/ui/core/artist_edit_action_widget.dart';
import 'package:tunomize/ui/core/album_edit_action_widget.dart';
import 'package:tunomize/ui/core/track_title_widget.dart';
import 'package:tunomize/ui/core/track_artwork_widget.dart';
import 'package:tunomize/ui/playlists/playlist_view_model.dart';

class TrackListItemWidget extends StatefulWidget {
  const TrackListItemWidget({super.key, this.onPlay, required this.trackIndex});

  final VoidCallback? onPlay;
  final int trackIndex;

  @override
  State<TrackListItemWidget> createState() => _TrackListItemWidgetState();
}

class _TrackListItemWidgetState extends State<TrackListItemWidget> {
  bool _isHovering = false;

  void _editTrack(BuildContext context, Track track) {
    showDialog<void>(
      context: context,
      builder: (_) => EditTrackDialogWidget(track: track),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<CollectionViewModel>(
      builder: (context, viewModel, _) {
        final track = viewModel.tracks[widget.trackIndex];
        final colors = Theme.of(context).colorScheme;
        final desktop = windowsClickCursor != null;
        final highlighted = desktop && _isHovering;
        return MouseRegion(
          onEnter: (_) => setState(() => _isHovering = true),
          onExit: (_) => setState(() => _isHovering = false),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Material(
              color: _isHovering && !desktop
                  ? colors.primaryContainer
                  : colors.surface,
              animationDuration: motionDuration(context, 140),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(
                  color: colors.primary.withValues(
                    alpha: highlighted ? .38 : 0,
                  ),
                ),
              ),
              elevation: highlighted ? 3 : 1,
              shadowColor: const Color(0x0C30215F),
              child: InkWell(
                mouseCursor: windowsClickCursor,
                borderRadius: BorderRadius.circular(18),
                onTap:
                    widget.onPlay ??
                    () => viewModel.selectTrack(widget.trackIndex),
                child: SongRowContent(
                  track: track,
                  leading: TrackArtworkWidget(
                    track: track,
                    colorIndex: widget.trackIndex,
                    size: 68,
                  ),
                  title: TrackTitleWidget(track: track),
                  trailing: Selector<PlaylistViewModel, bool>(
                    selector: (_, playlists) => playlists.isLiked(track),
                    builder: (context, liked, _) => Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: liked ? 'Unlike song' : 'Like song',
                          onPressed: () => context
                              .read<PlaylistViewModel>()
                              .toggleLiked(track),
                          icon: Icon(
                            liked ? Icons.favorite : Icons.favorite_border,
                            color: liked
                                ? Theme.of(context).colorScheme.error
                                : colors.onSurfaceVariant,
                          ),
                        ),
                        PopupMenuButton<String>(
                          tooltip: 'Track options',
                          icon: Icon(
                            Icons.more_horiz_rounded,
                            color: _isHovering
                                ? Theme.of(context).colorScheme.primary
                                : colors.onSurfaceVariant,
                          ),
                          onSelected: (value) async {
                            if (value == 'delete' &&
                                await confirmFileDeletion(context, track) ==
                                    true &&
                                context.mounted) {
                              try {
                                await viewModel.deleteFile(track);
                              } catch (_) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Could not delete file. Check file permissions.',
                                      ),
                                    ),
                                  );
                                }
                              }
                            }
                            if (!context.mounted) return;
                            if (value == 'edit') _editTrack(context, track);
                            if (value == 'edit_artist') {
                              final artist = viewModel.artistByName(
                                track.artist,
                              );
                              if (artist != null) {
                                showArtistEditDialog(context, artist);
                              }
                            }
                            if (value == 'edit_album' && track.album != null) {
                              final album = viewModel.albumByName(track.album!);
                              if (album != null) {
                                showAlbumEditDialog(context, album);
                              }
                            }
                            if (value == 'add_playlist') {
                              addToPlaylist(context, track);
                            }
                          },
                          itemBuilder: (context) => [
                            const PopupMenuItem(
                              value: 'delete',
                              child: Text('Delete music file…'),
                            ),
                            const PopupMenuItem(
                              value: 'edit',
                              child: Text('Edit details'),
                            ),
                            const PopupMenuItem(
                              value: 'add_playlist',
                              child: Text('Add to playlist'),
                            ),
                            const PopupMenuItem(
                              value: 'edit_artist',
                              child: Text('Edit artist'),
                            ),
                            if (track.album?.trim().isNotEmpty == true)
                              const PopupMenuItem(
                                value: 'edit_album',
                                child: Text('Edit album'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Keep the same geometry while replacing lightweight previews with controls.
class SongRowContent extends StatelessWidget {
  const SongRowContent({
    super.key,
    required this.track,
    this.leading,
    this.title,
    this.trailing,
  });

  final Track track;
  final Widget? leading;
  final Widget? title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final count = track.playCount;
    return Container(
      constraints: const BoxConstraints(minHeight: 82),
      padding: const EdgeInsetsDirectional.only(start: 7, end: 14),
      child: Row(
        children: [
          leading ??
              Icon(
                Icons.music_note_rounded,
                size: 68,
                color: theme.colorScheme.primary,
              ),
          const SizedBox(width: 10),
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
                Text(
                  count == 0
                      ? track.artist
                      : '${track.artist} · $count ${count == 1 ? 'play' : 'plays'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(width: 96, child: trailing),
        ],
      ),
    );
  }
}
