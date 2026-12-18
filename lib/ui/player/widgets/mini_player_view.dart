import 'package:tunomize/ui/player/widgets/queue_screen.dart';
import 'package:tunomize/ui/core/playback_motion.dart';
import 'dart:typed_data';
import 'package:tunomize/ui/playlists/widgets/playlists_screen.dart';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/core/artist_edit_action_widget.dart';
import 'package:tunomize/ui/core/album_edit_action_widget.dart';
import 'package:tunomize/ui/core/track_title_widget.dart';
import 'package:tunomize/ui/player/player_view_model.dart';
import 'package:tunomize/ui/playlists/playlist_view_model.dart';

class MiniPlayerView extends StatefulWidget {
  const MiniPlayerView({super.key, this.onPlaylistSelected});

  final ValueChanged<int>? onPlaylistSelected;

  @override
  State<MiniPlayerView> createState() => _MiniPlayerViewState();
}

class _MiniPlayerViewState extends State<MiniPlayerView> {
  double? _dragValue; // temp value while dragging

  String _formatDuration(Duration duration) {
    final minutes = duration.inMinutes;
    final seconds = duration.inSeconds % 60;
    return "${minutes.toString().padLeft(1, '0')}:${seconds.toString().padLeft(2, '0')}";
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<PlayerViewModel>(
      builder: (context, viewModel, build) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Slider + duration row
            ValueListenableBuilder(
              valueListenable: viewModel.activeTrackPosition,
              builder: (context, position, child) {
                return ValueListenableBuilder(
                  valueListenable: viewModel.activeTrackDuration,
                  builder: (context, duration, child) {
                    final maxSeconds = duration.inSeconds > 0
                        ? duration.inSeconds.toDouble()
                        : 1.0;

                    final currentSeconds =
                        _dragValue ??
                        position.inSeconds.toDouble().clamp(0.0, maxSeconds);

                    final previewing = _dragValue != null;

                    return Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24.0,
                        vertical: 0.0,
                      ),
                      child: Row(
                        children: [
                          // 👇 Current position with right padding
                          Padding(
                            padding: const EdgeInsets.only(right: 4.0),
                            child: Text(
                              _formatDuration(
                                Duration(seconds: currentSeconds.toInt()),
                              ),
                              style: TextStyle(
                                fontWeight: previewing
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                                color: previewing
                                    ? Theme.of(context).colorScheme.primary
                                    : Theme.of(
                                        context,
                                      ).colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),

                          // 👇 Slider takes available space
                          Expanded(
                            child: Slider(
                              value: currentSeconds,
                              max: maxSeconds,
                              // A zero duration means the source has not
                              // loaded, so seeking cannot work yet.
                              // Slider has no enabled flag; use null callbacks.
                              onChanged: duration.inSeconds <= 0
                                  ? null
                                  : (value) {
                                      setState(() {
                                        _dragValue = value;
                                      });
                                    },
                              onChangeEnd: duration.inSeconds <= 0
                                  ? null
                                  : (value) {
                                      viewModel.seekTo(
                                        Duration(seconds: value.toInt()),
                                      );
                                      setState(() {
                                        _dragValue = null;
                                      });
                                    },
                            ),
                          ),

                          // 👇 Total duration with left padding
                          Padding(
                            padding: const EdgeInsets.only(left: 4.0),
                            child: Text(_formatDuration(duration)),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),

            // Track info + controls
            Material(
              color: Colors.transparent,
              child: ListTile(
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: SizedBox(
                    width: 52,
                    height: 52,
                    child: AnimatedSwitcher(
                      duration: motionDuration(context),
                      child: viewModel.selectedAlbumCover.value != null
                          ? Image.memory(
                              viewModel.selectedAlbumCover.value as Uint8List,
                              key: ObjectKey(
                                viewModel.selectedAlbumCover.value,
                              ),
                              fit: BoxFit.cover,
                            )
                          : Container(
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    Color(0xFF7156E8),
                                    Color(0xFFE58BAE),
                                  ],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                              ),
                              child: const Icon(
                                Icons.graphic_eq_rounded,
                                color: Colors.white,
                              ),
                            ),
                    ),
                  ),
                ),
                title: ValueListenableBuilder(
                  valueListenable: viewModel.selectedTrack,
                  builder: (context, value, child) {
                    return value == null
                        ? Text("<NULL>")
                        : TrackTitleWidget(track: value);
                  },
                ),
                subtitle: ValueListenableBuilder(
                  valueListenable: viewModel.selectedTrack,
                  builder: (context, value, child) {
                    final artistName = value?.artist ?? '';
                    final albumName = value?.album;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Consumer<PlaylistViewModel>(
                          builder: (context, playlists, _) {
                            final playlist = playlists.activePlaylist;
                            if (playlist == null) {
                              return const SizedBox.shrink();
                            }
                            return InkWell(
                              onTap: widget.onPlaylistSelected == null
                                  ? null
                                  : () =>
                                        widget.onPlaylistSelected!(playlist.id),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 2,
                                ),
                                child: Text(
                                  'Playlist: ${playlist.name}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.primary,
                                    decoration: TextDecoration.underline,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                        ArtistEditActionWidget(
                          artistName: artistName,
                          child: Text('Artist: $artistName'),
                        ),
                        if (albumName != null && albumName.trim().isNotEmpty)
                          AlbumEditActionWidget(
                            albumName: albumName,
                            child: Text('Album: $albumName'),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Consumer<PlaylistViewModel>(
                  builder: (context, playlists, _) =>
                      ValueListenableBuilder<Track?>(
                        valueListenable: viewModel.selectedTrack,
                        builder: (context, track, _) {
                          final isLiked =
                              track != null && playlists.isLiked(track);
                          return IconButton(
                            tooltip: isLiked ? 'Unlike song' : 'Like song',
                            onPressed: track == null
                                ? null
                                : () => playlists.toggleLiked(track),
                            icon: Icon(
                              isLiked ? Icons.favorite : Icons.favorite_border,
                            ),
                            color: isLiked
                                ? Theme.of(context).colorScheme.error
                                : Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                          );
                        },
                      ),
                ),
                IconButton(
                  tooltip: 'Add to playlist',
                  icon: const Icon(Icons.playlist_add),
                  onPressed: viewModel.selectedTrack.value == null
                      ? null
                      : () => _addToPlaylist(
                          context,
                          viewModel.selectedTrack.value!,
                        ),
                ),
                const QueueModes(),
                IconButton(
                  icon: const Icon(Icons.skip_previous),
                  onPressed: () {
                    viewModel.previous();
                  },
                ),
                ValueListenableBuilder(
                  valueListenable: viewModel.selectedTrackStatus,
                  builder: (context, status, _) {
                    return IconButton.filled(
                      tooltip: status == TrackStatus.PLAYING ? 'Pause' : 'Play',
                      onPressed: viewModel.toggleTrackStatus,
                      icon: PlaybackIcon(
                        playing: status == TrackStatus.PLAYING,
                      ),
                    );
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.skip_next),
                  onPressed: () {
                    viewModel.next();
                  },
                ),
                if (Theme.of(context).platform != TargetPlatform.android)
                  ValueListenableBuilder(
                    valueListenable: viewModel.currentVolume,
                    builder: (_, volume, _) {
                      return SizedBox(
                        width: 140,
                        child: Slider(
                          value: volume,
                          min: 0.0,
                          max: 1.0,
                          onChanged: (value) {
                            viewModel.adjustVolume(value);
                          },
                        ),
                      );
                    },
                  ),
              ],
            ),
          ],
        );
      },
    );
  }

  Future<void> _addToPlaylist(BuildContext context, Track track) async {
    final vm = context.read<PlaylistViewModel>();
    final id = vm.userPlaylists.isEmpty
        ? await createPlaylist(context)
        : await showDialog<int>(
            context: context,
            builder: (dialogContext) => SimpleDialog(
              title: const Text('Add to playlist'),
              children: [
                for (final playlist in vm.userPlaylists)
                  SimpleDialogOption(
                    onPressed: () => Navigator.pop(dialogContext, playlist.id),
                    child: Text(playlist.name),
                  ),
              ],
            ),
          );
    if (id == null || !context.mounted) return;
    final playlist = vm.playlists.firstWhere((item) => item.id == id);
    await vm.addTrack(playlist, track);
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Added to ${playlist.name}')));
    }
  }
}
