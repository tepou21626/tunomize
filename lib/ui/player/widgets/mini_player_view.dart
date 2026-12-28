import 'package:flutter/services.dart';
import 'package:tunomize/ui/player/widgets/queue_screen.dart';
import 'package:tunomize/ui/core/playback_motion.dart';
import 'player_metadata.dart';
import 'package:tunomize/ui/playlists/widgets/playlists_screen.dart';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/collection/widgets/collection_screen.dart';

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
    final isWindows = Theme.of(context).platform == TargetPlatform.windows;
    final buttonSpacing = isWindows ? 8.0 : 0.0;
    return Consumer<PlayerViewModel>(
      builder: (context, viewModel, build) {
        final track = viewModel.selectedTrack.value;
        if (track == null) return const SizedBox.shrink();
        final artwork = PlayerCover(
          popOnHover: isWindows,
          track: track,
          cover: viewModel.selectedAlbumCover.value,
          size: isWindows ? 88 : 72,
        );
        final artistName = track.artist;
        final albumName = track.album;
        final trackInfo = ListTile(
          title: Align(
            alignment: Alignment.centerLeft,
            child: PlayerSongTitle(
              track,
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              onTap: () => editPlayerTrack(context, track),
            ),
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Consumer<PlaylistViewModel>(
                builder: (context, playlists, _) {
                  final playlist = playlists.activePlaylist;
                  if (playlist == null) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: PlayerLink(
                      'Playlist: ${playlist.name}',
                      popOnHover: isWindows,
                      onTap: widget.onPlaylistSelected == null
                          ? null
                          : () => widget.onPlaylistSelected!(playlist.id),
                    ),
                  );
                },
              ),
              PlayerLink(
                artistName,
                popOnHover: isWindows,
                onTap: () => context.read<OpenCollection>()(1, artistName),
              ),
              if (albumName != null && albumName.trim().isNotEmpty)
                PlayerLink(
                  albumName,
                  albumTrack: track,
                  popOnHover: isWindows,
                  onTap: () => context.read<OpenCollection>()(2, albumName),
                ),
            ],
          ),
        );
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Material(
              color: Colors.transparent,
              child: Row(
                children: [
                  const SizedBox(width: 16),
                  artwork,
                  Expanded(child: trackInfo),
                ],
              ),
            ),
            // Slider + duration row
            ValueListenableBuilder(
              valueListenable: viewModel.activeTrackPosition,
              builder: (context, position, child) {
                return ValueListenableBuilder(
                  valueListenable: viewModel.activeTrackDuration,
                  builder: (context, duration, child) {
                    final maxSeconds = duration.inMilliseconds > 0
                        ? duration.inMilliseconds / 1000
                        : 1.0;

                    final currentSeconds =
                        _dragValue?.clamp(0.0, maxSeconds) ??
                        (position.inMilliseconds / 1000).clamp(0.0, maxSeconds);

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
                              semanticFormatterCallback: (value) =>
                                  _formatDuration(
                                    Duration(seconds: value.round()),
                                  ),
                              max: maxSeconds,
                              // A zero duration means the source has not
                              // loaded, so seeking cannot work yet.
                              // Slider has no enabled flag; use null callbacks.
                              onChanged: duration.inMilliseconds <= 0
                                  ? null
                                  : (value) {
                                      setState(() {
                                        _dragValue = value;
                                      });
                                    },
                              onChangeEnd: duration.inMilliseconds <= 0
                                  ? null
                                  : (value) {
                                      viewModel.seekTo(
                                        Duration(
                                          milliseconds: (value * 1000).round(),
                                        ),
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

            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  tooltip: 'Previous',
                  iconSize: 30,
                  icon: const Icon(Icons.skip_previous),
                  onPressed: () {
                    viewModel.previous();
                  },
                ),
                ValueListenableBuilder(
                  valueListenable: viewModel.selectedTrackStatus,
                  builder: (context, status, _) {
                    return IconButton.filled(
                      style: IconButton.styleFrom(
                        minimumSize: const Size.square(60),
                        iconSize: 36,
                      ),
                      tooltip: status == TrackStatus.PLAYING ? 'Pause' : 'Play',
                      onPressed: viewModel.toggleTrackStatus,
                      icon: PlaybackIcon(
                        playing: status == TrackStatus.PLAYING,
                      ),
                    );
                  },
                ),
                IconButton(
                  tooltip: 'Next',
                  iconSize: 30,
                  icon: const Icon(Icons.skip_next),
                  onPressed: () {
                    viewModel.next();
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: buttonSpacing,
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
                                : () {
                                    HapticFeedback.selectionClick();
                                    playlists.toggleLiked(track);
                                  },
                            icon: LikeIcon(isLiked),
                          );
                        },
                      ),
                ),
                IconButton(
                  tooltip: 'Add to playlist',
                  icon: const Icon(Icons.playlist_add),
                  onPressed: viewModel.selectedTrack.value == null
                      ? null
                      : () => addToPlaylist(
                          context,
                          viewModel.selectedTrack.value!,
                        ),
                ),
                QueueModes(spacing: buttonSpacing),
                const ShuffleChip(),
                if (Theme.of(context).platform != TargetPlatform.android)
                  ValueListenableBuilder(
                    valueListenable: viewModel.currentVolume,
                    builder: (_, volume, _) {
                      return SizedBox(
                        width: 140,
                        child: Slider(
                          value: volume,
                          semanticFormatterCallback: (v) =>
                              'Volume ${(v * 100).round()}%',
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
            if (isWindows) const SizedBox(height: 4),
            if (Theme.of(context).platform == TargetPlatform.android)
              const SizedBox(height: 16),
          ],
        );
      },
    );
  }
}
