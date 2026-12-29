import 'package:tunomize/ui/player/widgets/clips_dialog.dart';
import 'package:tunomize/data/services/options.dart';
import 'package:tunomize/data/repositories/playback_repository.dart';
import 'package:flutter/services.dart';
import 'player_background.dart';
import 'package:tunomize/ui/playlists/playlist_view_model.dart';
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
            return ListenableBuilder(
              listenable: Listenable.merge([
                viewModel.selectedAlbumCover,
                options,
              ]),
              builder: (_, _) => Align(
                alignment: Alignment.bottomCenter,
                child: PlayerBackground(
                  collapsed: !isExpanded,
                  cover: viewModel.selectedAlbumCover.value,
                  child: _PlayerSize(
                    expanded: isExpanded,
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
                              child: HeroMode(
                                enabled: false,
                                child: IgnorePointer(child: old),
                              ),
                            ),
                          ?current,
                        ],
                      ),
                      child: isExpanded
                          ? ConstrainedBox(
                              constraints: BoxConstraints(
                                maxHeight:
                                    MediaQuery.sizeOf(context).height * .56,
                              ),
                              child: SingleChildScrollView(
                                primary: false,
                                child: Column(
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
                                                        status ==
                                                        TrackStatus.PLAYING,
                                                    color: Theme.of(
                                                      context,
                                                    ).colorScheme.primary,
                                                  ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              'NOW PLAYING',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: Theme.of(
                                                  context,
                                                ).colorScheme.primary,
                                                fontSize: 10,
                                                fontWeight: FontWeight.w600,
                                                letterSpacing: 1.2,
                                              ),
                                            ),
                                          ),
                                          _ImmersiveButton(onOpenPlayer),
                                          if (Theme.of(context).platform ==
                                              TargetPlatform.android)
                                            IconButton(
                                              tooltip: 'Volume',
                                              icon: _VolumeIcon(viewModel),
                                              onPressed: () => showModalBottomSheet<void>(
                                                context: context,
                                                builder: (_) => SafeArea(
                                                  child: Padding(
                                                    padding:
                                                        const EdgeInsets.all(
                                                          20,
                                                        ),
                                                    child: Row(
                                                      children: [
                                                        _VolumeIcon(viewModel),
                                                        Expanded(
                                                          child: ValueListenableBuilder(
                                                            valueListenable:
                                                                viewModel
                                                                    .currentVolume,
                                                            builder:
                                                                (
                                                                  _,
                                                                  volume,
                                                                  _,
                                                                ) => Slider(
                                                                  value: volume,
                                                                  onChanged:
                                                                      viewModel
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
                                                              ).invokeMethod<
                                                                void
                                                              >('output');
                                                            } on PlatformException {
                                                              if (context
                                                                  .mounted) {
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
                                            tooltip: 'Clip editor',
                                            onLongPress: () =>
                                                instantClip(context),
                                            icon: const Icon(Icons.content_cut),
                                            onPressed: () => showClips(context),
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
                                ),
                              ),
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
              ),
            );
          },
        );
      },
    );
  }
}

class _PlayerSize extends StatelessWidget {
  const _PlayerSize({required this.expanded, required this.child});
  final bool expanded;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final duration = motionDuration(context, expanded ? 380 : 280);
    if (duration == Duration.zero) return child;
    return AnimatedSize(
      duration: duration,
      curve: Curves.easeInOutCubic,
      alignment: Alignment.topCenter,
      child: child,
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
    final playback = context.read<PlaybackRepository?>();
    final isWindows = Theme.of(context).platform == TargetPlatform.windows;
    return GestureDetector(
      onHorizontalDragEnd: (event) {
        final speed = event.primaryVelocity ?? 0;
        if (speed.abs() < 180) return;
        HapticFeedback.selectionClick();
        speed < 0 ? viewModel.next() : viewModel.previous();
      },
      onVerticalDragEnd: (event) {
        if ((event.primaryVelocity ?? 0) < -120) {
          HapticFeedback.selectionClick();
          onOpenPlayer();
        }
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (playback != null)
            ListenableBuilder(
              listenable: options,
              builder: (_, _) {
                if (!Option.nextPreview.enabled) return const SizedBox.shrink();
                return ListenableBuilder(
                  listenable: Listenable.merge([
                    playback.queueChanged,
                    playback.currentIndex,
                    playback.repeat,
                  ]),
                  builder: (_, _) {
                    final tracks = playback.queue;
                    final index = (playback.currentIndex.value ?? -1) + 1;
                    if (tracks.isEmpty ||
                        index >= tracks.length && !playback.repeat.value) {
                      return const SizedBox.shrink();
                    }
                    final next = tracks[index % tracks.length];
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Text(
                        'Up next · ${next.title} — ${next.artist}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    );
                  },
                );
              },
            ),
          SizedBox(
            height:
                61 +
                (MediaQuery.textScalerOf(context).scale(30) - 30).clamp(
                      0,
                      100,
                    ) *
                    1.3,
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
                      size: 48,
                      popOnHover: isWindows,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          PlayerSongTitle(
                            track,
                            onTap: isWindows
                                ? () => editPlayerTrack(context, track)
                                : onExpand,
                            style: const TextStyle(
                              fontSize: 16,
                              height: 1.2,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 3),
                          PlayerLink(
                            track.artist,
                            popOnHover: isWindows,
                            onTap: () =>
                                context.read<OpenCollection>()(1, track.artist),
                            style: TextStyle(
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                              fontSize: 14,
                              height: 1.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (MediaQuery.sizeOf(context).width >= 380 &&
                        context.read<PlaylistViewModel?>() != null)
                      Selector<PlaylistViewModel, bool>(
                        selector: (_, lists) => lists.isLiked(track),
                        builder: (context, liked, _) => IconButton(
                          tooltip: liked ? 'Unlike song' : 'Like song',
                          icon: LikeIcon(liked),
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            context.read<PlaylistViewModel>().toggleLiked(
                              track,
                            );
                          },
                        ),
                      ),
                    IconButton(
                      tooltip: 'Previous',
                      onPressed: viewModel.previous,
                      icon: const Icon(Icons.skip_previous_rounded),
                    ),
                    ValueListenableBuilder<TrackStatus>(
                      valueListenable: viewModel.selectedTrackStatus,
                      builder: (context, status, _) => IconButton.filled(
                        style: IconButton.styleFrom(
                          shape: const CircleBorder(),
                        ),
                        tooltip: status == TrackStatus.PLAYING
                            ? 'Pause'
                            : 'Play',
                        onPressed: viewModel.toggleTrackStatus,
                        icon: PlaybackIcon(
                          playing: status == TrackStatus.PLAYING,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Next',
                      onPressed: viewModel.next,
                      icon: const Icon(Icons.skip_next_rounded),
                    ),
                    if (isWindows && MediaQuery.sizeOf(context).width >= 760)
                      _HoverVolume(viewModel),
                    if (MediaQuery.sizeOf(context).width >= 440)
                      _ImmersiveButton(onOpenPlayer),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: _CollapsedSeekBar(
              key: ValueKey(track.path),
              viewModel: viewModel,
            ),
          ),
        ],
      ),
    );
  }
}

class _VolumeIcon extends StatelessWidget {
  const _VolumeIcon(this.player);
  final PlayerViewModel player;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: player.currentVolume,
    builder: (context, volume, _) {
      final icon = volume == 0
          ? Icons.volume_off_rounded
          : volume < .5
          ? Icons.volume_down_rounded
          : Icons.volume_up_rounded;
      return AnimatedSwitcher(
        duration: motionDuration(context, 160),
        child: Icon(icon, key: ValueKey(icon)),
      );
    },
  );
}

class _HoverVolume extends StatelessWidget {
  const _HoverVolume(this.player);
  final PlayerViewModel player;
  @override
  Widget build(BuildContext context) => MenuAnchor(
    menuChildren: [
      SizedBox(
        width: 180,
        child: ValueListenableBuilder(
          valueListenable: player.currentVolume,
          builder: (_, volume, _) =>
              Slider(value: volume, onChanged: player.adjustVolume),
        ),
      ),
    ],
    builder: (_, controller, _) => IconButton(
      tooltip: 'Volume',
      onHover: (over) {
        if (over && !controller.isOpen) controller.open();
      },
      onPressed: () =>
          controller.isOpen ? controller.close() : controller.open(),
      icon: _VolumeIcon(player),
    ),
  );
}

class _CollapsedSeekBar extends StatefulWidget {
  const _CollapsedSeekBar({super.key, required this.viewModel});
  final PlayerViewModel viewModel;

  @override
  State<_CollapsedSeekBar> createState() => _CollapsedSeekBarState();
}

class _CollapsedSeekBarState extends State<_CollapsedSeekBar> {
  double? _preview;
  String _time(int milliseconds) {
    final seconds = milliseconds ~/ 1000;
    return "${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}";
  }

  @override
  Widget build(BuildContext context) {
    final player = widget.viewModel;
    return ListenableBuilder(
      listenable: Listenable.merge([
        player.activeTrackDuration,
        player.activeTrackPosition,
      ]),
      builder: (context, _) {
        final end = player.activeTrackDuration.value.inMilliseconds;
        final position = player.activeTrackPosition.value.inMilliseconds;
        final progress = end <= 0
            ? 0.0
            : _preview ?? (position / end).clamp(0.0, 1.0);
        final windows = Theme.of(context).platform == TargetPlatform.windows;
        final elapsed = _time((progress * end).round());
        final slider = ClipMarkers(
          path: player.selectedTrack.value?.path,
          total: end,
          child: SizedBox(
            height: 24,
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                showValueIndicator: windows ? ShowValueIndicator.onDrag : null,
                trackHeight: _preview == null ? 3 : 6,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
              ),
              child: Slider(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                value: progress,
                label: windows ? elapsed : null,
                onChanged: end <= 0
                    ? null
                    : (value) => setState(() => _preview = value),
                onChangeEnd: end <= 0
                    ? null
                    : (value) {
                        setState(() => _preview = null);
                        player.seekTo(
                          Duration(milliseconds: (value * end).round()),
                        );
                      },
              ),
            ),
          ),
        );
        if (!windows) return slider;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              Text(elapsed, style: Theme.of(context).textTheme.labelSmall),
              Expanded(child: slider),
              Text(_time(end), style: Theme.of(context).textTheme.labelSmall),
            ],
          ),
        );
      },
    );
  }
}
