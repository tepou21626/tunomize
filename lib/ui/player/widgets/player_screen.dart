import 'package:tunomize/ui/core/playback_motion.dart';
import 'player_metadata.dart';

import 'package:tunomize/ui/core/desktop_hover.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/player/player_view_model.dart';
import 'package:tunomize/ui/player/widgets/mini_player_view.dart';
import 'package:tunomize/ui/collection/widgets/collection_screen.dart';

class PlayerScreen extends StatelessWidget {
  const PlayerScreen({
    super.key,
    required this.isExpanded,
    required this.onToggleExpanded,
    this.onPlaylistSelected,
  });

  final bool isExpanded;
  final VoidCallback onToggleExpanded;
  final ValueChanged<int>? onPlaylistSelected;

  @override
  Widget build(BuildContext context) {
    return Consumer<PlayerViewModel>(
      builder: (context, viewModel, _) {
        return ValueListenableBuilder<Track?>(
          valueListenable: viewModel.selectedTrack,
          builder: (context, track, _) {
            if (track == null) return const SizedBox.shrink();
            return Align(
              alignment: Alignment.bottomCenter,
              child: AnimatedSize(
                duration: motionDuration(context, 220),
                curve: Curves.easeInOut,
                alignment: Alignment.bottomCenter,
                child: Container(
                  width: double.infinity,
                  margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: Theme.of(
                        context,
                      ).colorScheme.primary.withValues(alpha: 0.55),
                      width: 1.5,
                    ),
                    gradient: LinearGradient(
                      colors: [
                        Theme.of(context).colorScheme.primaryContainer,
                        Theme.of(context).colorScheme.secondaryContainer,
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.all(Radius.circular(24)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.16),
                        blurRadius: 22,
                        offset: Offset(0, 7),
                      ),
                    ],
                  ),
                  child: isExpanded
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(
                                left: 22,
                                top: 8,
                                right: 12,
                                bottom: 0,
                              ),
                              child: Row(
                                children: [
                                  SizedBox.square(
                                    dimension: 19,
                                    child: ValueListenableBuilder(
                                      valueListenable:
                                          viewModel.selectedTrackStatus,
                                      builder: (context, status, _) =>
                                          PlaybackWave(
                                            playing:
                                                status == TrackStatus.PLAYING,
                                            color: Theme.of(
                                              context,
                                            ).colorScheme.primary,
                                          ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'NOW PLAYING',
                                    style: TextStyle(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.primary,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 1.2,
                                    ),
                                  ),
                                  const Spacer(),
                                  if (Theme.of(context).platform ==
                                      TargetPlatform.android)
                                    IconButton(
                                      tooltip: 'Volume',
                                      icon: const Icon(Icons.volume_up_rounded),
                                      onPressed: () => showModalBottomSheet<void>(
                                        context: context,
                                        builder: (_) => SafeArea(
                                          child: Padding(
                                            padding: const EdgeInsets.all(20),
                                            child: Row(
                                              children: [
                                                const Icon(
                                                  Icons.volume_up_rounded,
                                                ),
                                                Expanded(
                                                  child: ValueListenableBuilder(
                                                    valueListenable:
                                                        viewModel.currentVolume,
                                                    builder: (_, volume, _) =>
                                                        Slider(
                                                          value: volume,
                                                          onChanged: viewModel
                                                              .adjustVolume,
                                                        ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  IconButton(
                                    tooltip: 'Collapse player',
                                    onPressed: onToggleExpanded,
                                    icon: const Icon(
                                      Icons.keyboard_arrow_down_rounded,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            MiniPlayerView(
                              onPlaylistSelected: onPlaylistSelected,
                            ),
                          ],
                        )
                      : _CollapsedPlayerBar(
                          track: track,
                          viewModel: viewModel,
                          onExpand: onToggleExpanded,
                        ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _CollapsedPlayerBar extends StatelessWidget {
  const _CollapsedPlayerBar({
    required this.track,
    required this.viewModel,
    required this.onExpand,
  });

  final Track track;
  final PlayerViewModel viewModel;
  final VoidCallback onExpand;

  @override
  Widget build(BuildContext context) {
    final cover = viewModel.selectedAlbumCover.value;
    return SizedBox(
      height: 76,
      child: Tooltip(
        message: 'Expand player',
        child: InkWell(
          mouseCursor: windowsClickCursor,
          onTap: onExpand,
          child: Row(
            children: [
              const SizedBox(width: 12),
              PlayerCover(track: track, cover: cover, size: 50),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PlayerLink(
                      track.title,
                      onTap: onExpand,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 3),
                    PlayerLink(
                      track.artist,
                      onTap: () =>
                          context.read<OpenCollection>()(1, track.artist),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                    if (track.album != null && track.album!.trim().isNotEmpty)
                      PlayerLink(
                        track.album!,
                        onTap: () =>
                            context.read<OpenCollection>()(2, track.album!),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontSize: 10,
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Previous',
                onPressed: viewModel.previous,
                icon: const Icon(Icons.skip_previous),
              ),
              ValueListenableBuilder<TrackStatus>(
                valueListenable: viewModel.selectedTrackStatus,
                builder: (context, status, _) => IconButton.filledTonal(
                  tooltip: status == TrackStatus.PLAYING ? 'Pause' : 'Play',
                  onPressed: viewModel.toggleTrackStatus,
                  icon: PlaybackIcon(playing: status == TrackStatus.PLAYING),
                ),
              ),
              IconButton(
                tooltip: 'Next',
                onPressed: viewModel.next,
                icon: const Icon(Icons.skip_next),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
