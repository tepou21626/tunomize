import 'package:flutter/services.dart';
import 'player_background.dart';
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
    required this.onOpenPlayer,
    this.onPlaylistSelected,
  });

  final bool isExpanded;
  final VoidCallback onToggleExpanded;
  final VoidCallback onOpenPlayer;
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
              child: PlayerBackground(
                collapsed: !isExpanded,
                cover: viewModel.selectedAlbumCover.value,
                child: AnimatedSize(
                  duration: motionDuration(context, isExpanded ? 360 : 280),
                  curve: Curves.easeInOutCubic,
                  alignment: Alignment.topCenter,
                  child: AnimatedSwitcher(
                    duration: motionDuration(context, 200),
                    switchInCurve: Curves.easeOut,
                    // Only the incoming controls determine the target height.
                    layoutBuilder: (current, previous) => Stack(
                      clipBehavior: Clip.none,
                      children: [
                        for (final old in previous)
                          Positioned(
                            top: 0,
                            left: 0,
                            right: 0,
                            child: IgnorePointer(child: old),
                          ),
                        ?current,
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
                                    _ImmersiveButton(onOpenPlayer),
                                    if (Theme.of(context).platform ==
                                        TargetPlatform.android)
                                      IconButton(
                                        tooltip: 'Volume',
                                        icon: const Icon(
                                          Icons.volume_up_rounded,
                                        ),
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
                                                      valueListenable: viewModel
                                                          .currentVolume,
                                                      builder: (_, volume, _) =>
                                                          Slider(
                                                            value: volume,
                                                            onChanged: viewModel
                                                                .adjustVolume,
                                                          ),
                                                    ),
                                                  ),
                                                  IconButton(
                                                    tooltip:
                                                        'Change audio output',
                                                    icon: const Icon(
                                                      Icons
                                                          .speaker_group_outlined,
                                                    ),
                                                    onPressed: () async {
                                                      try {
                                                        await const MethodChannel(
                                                          'tunomize/widget',
                                                        ).invokeMethod<void>(
                                                          'output',
                                                        );
                                                      } on PlatformException {
                                                        if (context.mounted) {
                                                          ScaffoldMessenger.of(
                                                            context,
                                                          ).showSnackBar(
                                                            const SnackBar(
                                                              content: Text(
                                                                'Could not open audio output settings.',
                                                              ),
                                                            ),
                                                          );
                                                        }
                                                      }
                                                    },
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
                            onOpenPlayer: onOpenPlayer,
                          ),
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

class _ImmersiveButton extends StatelessWidget {
  const _ImmersiveButton(this.onPressed);
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Immersive player',
    onPressed: onPressed,
    icon: const Icon(Icons.fullscreen_rounded),
  );
}

class _CollapsedPlayerBar extends StatelessWidget {
  const _CollapsedPlayerBar({
    required this.track,
    required this.viewModel,
    required this.onExpand,
    required this.onOpenPlayer,
  });

  final Track track;
  final PlayerViewModel viewModel;
  final VoidCallback onExpand;
  final VoidCallback onOpenPlayer;

  @override
  Widget build(BuildContext context) {
    final cover = viewModel.selectedAlbumCover.value;
    final isWindows = Theme.of(context).platform == TargetPlatform.windows;
    return SizedBox(
      height: 76,
      child: Semantics(
        button: true,
        label: 'Expand player',
        child: InkWell(
          mouseCursor: windowsClickCursor,
          hoverColor: Colors.transparent,
          onTap: onExpand,
          child: Row(
            children: [
              const SizedBox(width: 12),
              PlayerCover(
                track: track,
                cover: cover,
                size: 50,
                popOnHover: isWindows,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PlayerLink(
                      track.title,
                      popOnHover: isWindows,
                      onTap: isWindows
                          ? () => editPlayerTrack(context, track)
                          : onExpand,
                      style: const TextStyle(
                        fontSize: 16,
                        height: 1.2,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    PlayerLink(
                      track.artist,
                      popOnHover: isWindows,
                      onTap: () =>
                          context.read<OpenCollection>()(1, track.artist),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 14,
                        height: 1.2,
                      ),
                    ),
                    if (track.album != null && track.album!.trim().isNotEmpty)
                      PlayerLink(
                        track.album!,
                        albumTrack: track,
                        popOnHover: isWindows,
                        onTap: () =>
                            context.read<OpenCollection>()(2, track.album!),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontSize: 12,
                          height: 1.2,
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
              _ImmersiveButton(onOpenPlayer),
            ],
          ),
        ),
      ),
    );
  }
}
