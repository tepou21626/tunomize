import 'song_row_content.dart';
import 'package:tunomize/data/repositories/playback_repository.dart';
import 'package:tunomize/ui/playlists/widgets/playlists_screen.dart';
import 'package:tunomize/ui/core/desktop_hover.dart';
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
  const TrackListItemWidget({
    super.key,
    this.onPlay,
    this.showYear = false,
    this.source,
    required this.trackIndex,
  });

  final VoidCallback? onPlay;
  final bool showYear;
  final int trackIndex;
  final List<Track>? source;

  @override
  State<TrackListItemWidget> createState() => _TrackListItemWidgetState();
}

class _TrackListItemWidgetState extends State<TrackListItemWidget> {
  bool _isHovering = false;

  Future<void> _enqueue(Track track) async {
    await context.read<PlaybackRepository>().enqueue(track);
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Queued ${track.title}')));
    }
  }

  Future<bool> _swipe(DismissDirection direction, Track track) async {
    if (direction == DismissDirection.startToEnd) {
      await context.read<PlaylistViewModel>().toggleLiked(track);
    } else {
      final action = await showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        builder: (context) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.queue_music),
                title: const Text('Add to queue'),
                onTap: () => Navigator.pop(context, 'queue'),
              ),
              ListTile(
                leading: const Icon(Icons.playlist_add),
                title: const Text('Add to playlist'),
                onTap: () => Navigator.pop(context, 'playlist'),
              ),
            ],
          ),
        ),
      );
      if (!mounted) return false;
      if (action == 'queue') await _enqueue(track);
      if (action == 'playlist' && mounted) addToPlaylist(context, track);
    }
    return false;
  }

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
        final track = (widget.source ?? viewModel.tracks)[widget.trackIndex];
        final colors = Theme.of(context).colorScheme;
        final desktop = windowsClickCursor != null;
        final highlighted = desktop && _isHovering;
        return Dismissible(
          key: ValueKey(track.path),
          dismissThresholds: const {
            DismissDirection.startToEnd: .25,
            DismissDirection.endToStart: .25,
          },
          confirmDismiss: (direction) => _swipe(direction, track),
          background: Container(
            alignment: AlignmentDirectional.centerStart,
            padding: const EdgeInsets.all(18),
            color: colors.errorContainer,
            child: Icon(Icons.favorite, color: colors.onErrorContainer),
          ),
          secondaryBackground: Container(
            alignment: AlignmentDirectional.centerEnd,
            padding: const EdgeInsets.all(18),
            color: colors.primaryContainer,
            child: Icon(Icons.playlist_add, color: colors.onPrimaryContainer),
          ),
          child: MouseRegion(
            onEnter: (_) => setState(() => _isHovering = true),
            onExit: (_) => setState(() => _isHovering = false),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: HoverPop(
                active: _isHovering,
                child: Material(
                  color: colors.surface,
                  animationDuration: hoverDuration(context),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                  elevation: highlighted ? 3 : 1,
                  shadowColor: const Color(0x0C30215F),
                  child: InkWell(
                    hoverDuration: hoverDuration(context),
                    hoverColor: desktop ? null : colors.primaryContainer,
                    mouseCursor: windowsClickCursor,
                    borderRadius: BorderRadius.circular(18),
                    onTap:
                        widget.onPlay ??
                        () => viewModel.selectTrack(
                          widget.trackIndex,
                          source: widget.source,
                        ),
                    child: SongRowContent(
                      showYear: widget.showYear,
                      track: track,
                      leading: SongRowArtwork(
                        track: track,
                        colorIndex: widget.trackIndex,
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
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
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
                                if (value == 'edit_album' &&
                                    track.album != null) {
                                  final album = viewModel.albumByName(
                                    track.album!,
                                  );
                                  if (album != null) {
                                    showAlbumEditDialog(context, album);
                                  }
                                }
                                if (value == 'enqueue') await _enqueue(track);
                                if (value == 'add_playlist' &&
                                    context.mounted) {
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
                                  value: 'enqueue',
                                  child: Text('Add to queue'),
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
            ),
          ),
        );
      },
    );
  }
}
