import 'package:tunomize/ui/core/ui_metrics.dart';
import 'playback_motion.dart';
import 'package:tunomize/data/services/options.dart';
import 'package:tunomize/ui/core/track_selection.dart';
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
  final menu = GlobalKey<PopupMenuButtonState<String>>();
  bool _isHovering = false;

  Future<void> _enqueue(Track track) async {
    final playback = context.read<PlaybackRepository>();
    final version = playback.queueChanged.value + 1;
    await playback.enqueue(track);
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Queued ${track.title}'),
            action: SnackBarAction(
              label: 'Undo',
              onPressed: () {
                if (playback.queueChanged.value == version) {
                  playback.removeTrack(playback.queue.length - 1);
                } else if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Queue changed. Remove the song from Queue.',
                      ),
                    ),
                  );
                }
              },
            ),
          ),
        );
    }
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
        final playback = context.read<PlaybackRepository?>();
        final desktop = windowsClickCursor != null;
        final highlighted = desktop && _isHovering;
        final tile = SelectableTrack(
          track: track,
          child: MouseRegion(
            key: ValueKey(track.path),
            onEnter: (_) => setState(() => _isHovering = true),
            onExit: (_) => setState(() => _isHovering = false),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: HoverPop(
                active: _isHovering,
                child: Material(
                  color: colors.surface,
                  animationDuration: hoverDuration(context),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(UiMetrics.rowRadius),
                  ),
                  elevation: highlighted ? 1 : 0,
                  shadowColor: const Color(0x0C30215F),
                  child: InkWell(
                    hoverDuration: hoverDuration(context),
                    focusColor: colors.primary.withValues(alpha: .18),
                    hoverColor: colors.onSurface.withValues(alpha: .06),
                    mouseCursor: windowsClickCursor,
                    borderRadius: BorderRadius.circular(UiMetrics.rowRadius),
                    onTap:
                        widget.onPlay ??
                        () => viewModel.selectTrack(
                          widget.trackIndex,
                          source: widget.source,
                        ),
                    child: SongRowContent(
                      showYear: widget.showYear,
                      track: track,
                      leading: ListenableBuilder(
                        listenable: Listenable.merge([
                          playback?.currentTrack,
                          playback?.status,
                          options,
                        ]),
                        child: SongRowArtwork(
                          track: track,
                          colorIndex: widget.trackIndex,
                        ),
                        builder: (_, art) {
                          if (Option.indicator.value != 2 ||
                              playback == null ||
                              playback.currentTrack.value?.path != track.path) {
                            return art!;
                          }
                          return Stack(
                            children: [
                              art!,
                              Positioned(
                                right: 2,
                                bottom: 2,
                                child: CircleAvatar(
                                  radius: 14,
                                  backgroundColor: colors.primary,
                                  child: SizedBox.square(
                                    dimension: 16,
                                    child:
                                        playback.status.value !=
                                            TrackStatus.PLAYING
                                        ? Icon(
                                            Icons.pause_rounded,
                                            size: 16,
                                            color: colors.onPrimary,
                                          )
                                        : PlaybackWave(
                                            playing: true,
                                            color: colors.onPrimary,
                                          ),
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                      title: TrackTitleWidget(track: track),
                      trailing: Selector<PlaylistViewModel, bool>(
                        selector: (_, playlists) => playlists.isLiked(track),
                        builder: (context, liked, _) => Row(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            if (highlighted)
                              IconButton(
                                tooltip: 'Queue song',
                                icon: const Icon(Icons.add_to_queue),
                                onPressed: () => _enqueue(track),
                              ),
                            IconButton(
                              tooltip: liked ? 'Unlike song' : 'Like song',
                              onPressed: () => context
                                  .read<PlaylistViewModel>()
                                  .toggleLiked(track),
                              icon: LikeIcon(liked),
                            ),
                            PopupMenuButton<String>(
                              key: menu,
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
                                const PopupMenuItem(
                                  value: 'delete',
                                  child: Text('Delete'),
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
        if (!desktop) return tile;
        return GestureDetector(
          onSecondaryTap: () => menu.currentState?.showButtonMenu(),
          child: Draggable<Track>(
            data: track,
            feedback: Material(
              elevation: 6,
              borderRadius: BorderRadius.circular(14),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(track.title),
              ),
            ),
            child: tile,
          ),
        );
      },
    );
  }
}
