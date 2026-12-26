import 'package:tunomize/data/repositories/playback_repository.dart';
import 'package:tunomize/ui/core/playback_motion.dart';
import 'package:tunomize/ui/playlists/playlist_view_model.dart';
import 'queue_screen.dart';
import 'package:tunomize/ui/core/overflow_label.dart';
import 'dart:ui' as ui;
import 'package:tunomize/data/services/options.dart';
import 'dart:math' as math;
import 'package:shared_preferences/shared_preferences.dart';
import 'lyrics_view.dart';
import 'equalizer_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/data/services/mp3_gain.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/player/player_view_model.dart';

enum VisualStyle { off, bars, wave, dots }

class ListeningScreen extends StatefulWidget {
  const ListeningScreen({
    super.key,
    this.onRestore,
    this.onPin,
    this.pinned = false,
  });
  final VoidCallback? onRestore, onPin;
  final bool pinned;
  @override
  State<ListeningScreen> createState() => _ListeningScreenState();
}

class _ListeningScreenState extends State<ListeningScreen> {
  VisualStyle style = VisualStyle.off;
  final pages = PageController();
  int page = 0;
  void go(int target) {
    if (!pages.hasClients) return;
    final duration = motionDuration(context, 240);
    if (duration == Duration.zero) {
      pages.jumpToPage(target);
    } else {
      pages.animateToPage(
        target,
        duration: duration,
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void dispose() {
    pages.dispose();
    super.dispose();
  }

  bool changed = false;

  @override
  void initState() {
    super.initState();
    if (widget.onRestore == null) restoreStyle();
  }

  Future<void> restoreStyle() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted && !changed) {
      setState(
        () => style = VisualStyle.values.firstWhere(
          (s) => s.name == prefs.getString('player.visualizer'),
          orElse: () => VisualStyle.off,
        ),
      );
    }
  }

  Future<void> selectStyle(VisualStyle value) async {
    changed = true;
    setState(() => style = value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('player.visualizer', value.name);
  }

  Widget _background(
    BuildContext context,
    PlayerViewModel player,
    bool compact,
    Widget child,
  ) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            colors.primaryContainer,
            colors.surface,
            colors.secondaryContainer,
          ],
        ),
      ),
      child: ListenableBuilder(
        listenable: Listenable.merge([options, player.selectedAlbumCover]),
        child: child,
        builder: (context, child) {
          final cover = player.selectedAlbumCover.value;
          final sigma = Option.blur.value.toDouble();
          return Stack(
            fit: StackFit.expand,
            children: [
              if (!compact &&
                  cover != null &&
                  cover.isNotEmpty &&
                  Option.intensity.enabled)
                Opacity(
                  opacity: Option.intensity.value / 100,
                  child: ImageFiltered(
                    imageFilter: ui.ImageFilter.blur(
                      sigmaX: sigma,
                      sigmaY: sigma,
                      tileMode: ui.TileMode.clamp,
                    ),
                    child: Image.memory(
                      cover,
                      fit: BoxFit.cover,
                      cacheWidth: 600,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                ),
              child!,
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlayerViewModel>();
    final playback = context.read<PlaybackRepository?>();
    final playlists = context.watch<PlaylistViewModel?>();
    final compact = widget.onRestore != null;
    final theme = Theme.of(context);
    final modeSpacing = theme.platform == TargetPlatform.windows ? 8.0 : 0.0;
    final colors = theme.colorScheme;
    return Scaffold(
      body: _background(
        context,
        player,
        compact,
        SafeArea(
          child: ListenableBuilder(
            listenable: Listenable.merge([
              player.selectedTrack,
              player.selectedAlbumCover,
              player.selectedTrackStatus,
            ]),
            builder: (context, _) {
              final song = player.selectedTrack.value;
              final cover = player.selectedAlbumCover.value;
              final playing =
                  player.selectedTrackStatus.value == TrackStatus.PLAYING;
              final art = ClipRRect(
                borderRadius: BorderRadius.circular(
                  Option.corners.value.toDouble() / (compact ? 2 : 1),
                ),
                child: AnimatedSwitcher(
                  duration: motionDuration(context, 320),
                  child: cover == null || cover.isEmpty
                      ? ColoredBox(
                          color: colors.primaryContainer,
                          child: Center(
                            child: Icon(
                              Icons.album_rounded,
                              size: compact ? 42 : 90,
                              color: colors.primary,
                            ),
                          ),
                        )
                      : Image.memory(
                          cover,
                          fit: BoxFit.cover,
                          key: ObjectKey(cover),
                          cacheWidth: compact ? 200 : 1000,
                          errorBuilder: (_, _, _) => const Icon(Icons.album),
                        ),
                ),
              );
              final title = Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: compact
                    ? CrossAxisAlignment.start
                    : CrossAxisAlignment.center,
                children: [
                  OverflowLabel(
                    song?.title ?? 'Choose a song in Library',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        (compact
                                ? theme.textTheme.titleMedium
                                : theme.textTheme.headlineSmall)
                            ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  if (song != null)
                    OverflowLabel(
                      song.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                ],
              );
              final controls = Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Previous',
                    onPressed: song == null ? null : player.previous,
                    icon: const Icon(Icons.skip_previous_rounded),
                  ),
                  IconButton.filled(
                    tooltip: playing ? 'Pause' : 'Play',
                    style: IconButton.styleFrom(
                      shape: const CircleBorder(),
                      padding: EdgeInsets.all(compact ? 8 : 14),
                    ),
                    iconSize: compact ? 24 : 38,
                    onPressed: song == null ? null : player.toggleTrackStatus,
                    icon: Icon(
                      playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Next',
                    onPressed: song == null ? null : player.next,
                    icon: const Icon(Icons.skip_next_rounded),
                  ),
                ],
              );
              if (compact) {
                return Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SizedBox(
                      width: 396,
                      child: Row(
                        children: [
                          SizedBox.square(dimension: 104, child: art),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  children: [
                                    Expanded(child: title),
                                    IconButton(
                                      tooltip: 'Always on top',
                                      isSelected: widget.pinned,
                                      onPressed: widget.onPin,
                                      icon: const Icon(Icons.push_pin_outlined),
                                      selectedIcon: const Icon(Icons.push_pin),
                                    ),
                                    IconButton(
                                      tooltip: 'Restore window',
                                      onPressed: widget.onRestore,
                                      icon: const Icon(Icons.open_in_full),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                controls,
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }
              final details = Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  title,
                  if (song != null && style != VisualStyle.off)
                    _Visualizer(
                      key: ValueKey(song.path),
                      path: song.path,
                      style: style,
                      player: player,
                    ),
                  if (song != null)
                    ListenableBuilder(
                      listenable: Listenable.merge([
                        player.activeTrackDuration,
                        player.activeTrackPosition,
                      ]),
                      builder: (_, child) {
                        final end =
                            player.activeTrackDuration.value.inMilliseconds;
                        if (end <= 0) return const SizedBox(height: 16);
                        return ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 380),
                          child: Slider(
                            max: end.toDouble(),
                            value: player
                                .activeTrackPosition
                                .value
                                .inMilliseconds
                                .clamp(0, end)
                                .toDouble(),
                            onChanged: (v) => player.seekTo(
                              Duration(milliseconds: v.round()),
                            ),
                          ),
                        );
                      },
                    ),
                  controls,
                  if (song != null) ...[
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      spacing: modeSpacing,
                      children: [
                        if (playback != null) QueueModes(spacing: modeSpacing),
                        if (playlists != null)
                          IconButton(
                            tooltip: playlists.isLiked(song)
                                ? 'Unlike song'
                                : 'Like song',
                            isSelected: playlists.isLiked(song),
                            selectedIcon: const Icon(Icons.favorite_rounded),
                            icon: const Icon(Icons.favorite_border_rounded),
                            onPressed: () => playlists.toggleLiked(song),
                          ),
                      ],
                    ),
                  ],
                ],
              );
              return Column(
                children: [
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Back',
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.keyboard_arrow_down_rounded),
                      ),
                      const Spacer(),
                      IconButton(
                        tooltip: 'Synced lyrics',
                        isSelected: page == 1,
                        icon: const Icon(Icons.lyrics_outlined),
                        selectedIcon: const Icon(Icons.lyrics),
                        onPressed: song == null
                            ? null
                            : () => go(page == 1 ? 0 : 1),
                      ),
                      if (playback != null)
                        IconButton(
                          tooltip: 'Play queue',
                          isSelected: page == 2,
                          icon: const Icon(Icons.queue_music_rounded),
                          onPressed: () => go(page == 2 ? 0 : 2),
                        ),
                      IconButton(
                        tooltip: 'Equalizer',
                        icon: const Icon(Icons.tune),
                        onPressed: () => showDialog<void>(
                          context: context,
                          builder: (_) => const EqualizerDialog(),
                        ),
                      ),
                      PopupMenuButton<VisualStyle>(
                        tooltip: 'Visualizer',
                        initialValue: style,
                        onSelected: selectStyle,
                        icon: const Icon(Icons.graphic_eq_rounded),
                        itemBuilder: (_) => [
                          for (final value in VisualStyle.values)
                            CheckedPopupMenuItem(
                              value: value,
                              checked: value == style,
                              child: Text(switch (value) {
                                VisualStyle.off => 'Off',
                                VisualStyle.bars => 'Bars',
                                VisualStyle.wave => 'Wave',
                                VisualStyle.dots => 'Dots',
                              }),
                            ),
                        ],
                      ),
                    ],
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                      child: LayoutBuilder(
                        builder: (_, box) {
                          final wide = box.maxWidth > box.maxHeight * 1.25;
                          final image = PageView(
                            controller: pages,
                            onPageChanged: (i) => setState(() => page = i),
                            children: [
                              Center(
                                child: AspectRatio(aspectRatio: 1, child: art),
                              ),
                              if (song != null)
                                LyricsView(
                                  song.path,
                                  player,
                                  key: ValueKey(song.path),
                                )
                              else
                                const Center(
                                  child: Text('Choose a song to see lyrics'),
                                ),
                              if (playback != null)
                                ListenableBuilder(
                                  listenable: Listenable.merge([
                                    playback.currentIndex,
                                    playback.queueChanged,
                                  ]),
                                  builder: (_, _) {
                                    final queue = playback.queue;
                                    if (queue.isEmpty) {
                                      return const Center(
                                        child: Text('Queue is empty'),
                                      );
                                    }
                                    return ListView.builder(
                                      itemCount: queue.length,
                                      itemBuilder: (_, i) => ListTile(
                                        selected:
                                            i == playback.currentIndex.value,
                                        leading: Text('${i + 1}'),
                                        title: Text(
                                          queue[i].title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        subtitle: Text(
                                          queue[i].artist,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        onTap: () => playback.playAtIndex(i),
                                      ),
                                    );
                                  },
                                ),
                            ],
                          );
                          final info = Center(
                            heightFactor: wide ? null : 1,
                            child: SingleChildScrollView(child: details),
                          );
                          if (wide) {
                            return Row(
                              children: [
                                Expanded(child: image),
                                const SizedBox(width: 24),
                                Expanded(child: info),
                              ],
                            );
                          }
                          return Column(
                            children: [
                              Expanded(child: image),
                              const SizedBox(height: 16),
                              ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxHeight: box.maxHeight * .55,
                                ),
                                child: info,
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Visualizer extends StatefulWidget {
  const _Visualizer({
    super.key,
    required this.path,
    required this.player,
    required this.style,
  });
  final String path;
  final PlayerViewModel player;
  final VisualStyle style;
  @override
  State<_Visualizer> createState() => _VisualizerState();
}

class _VisualizerState extends State<_Visualizer> {
  late final envelope = loadEnvelope(widget.path);
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 64,
    width: 340,
    child: FutureBuilder(
      future: envelope,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Text('Visualization unavailable for this file'),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: LinearProgressIndicator());
        }
        return ValueListenableBuilder(
          valueListenable: widget.player.activeTrackPosition,
          builder: (context, position, _) => CustomPaint(
            painter: _LevelPainter(
              snapshot.requireData,
              position,
              widget.style,
              Theme.of(context).colorScheme.primary,
            ),
          ),
        );
      },
    ),
  );
}

class _LevelPainter extends CustomPainter {
  _LevelPainter(this.data, this.position, this.style, this.color);
  final FrameEnvelope data;
  final Duration position;
  final VisualStyle style;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;
    final path = Path();
    final center = position.inMilliseconds / data.frameMs;
    const count = 48;
    for (var i = 0; i < count; i++) {
      final frame = (center + i - count / 2).floor();
      final level = frame < 0 || frame >= data.levels.length
          ? 0
          : data.levels[frame];
      final height = math.max(
        1.0,
        ((level - 125) / 90).clamp(0, 1) * size.height * .42,
      );
      final x = size.width * (i + .5) / count;
      final top = Offset(x, size.height / 2 - height);
      final bottom = Offset(x, size.height / 2 + height);
      switch (style) {
        case VisualStyle.bars:
          canvas.drawLine(top, bottom, paint);
        case VisualStyle.dots:
          canvas.drawCircle(top, 1, paint);
          canvas.drawCircle(bottom, 1, paint);
        case VisualStyle.wave:
          final point = i.isEven ? top : bottom;
          if (i == 0) {
            path.moveTo(point.dx, point.dy);
          } else {
            path.lineTo(point.dx, point.dy);
          }
        case VisualStyle.off:
          break;
      }
    }
    if (style == VisualStyle.wave) canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_LevelPainter old) =>
      old.position != position ||
      old.style != style ||
      old.data != data ||
      old.color != color;
}
