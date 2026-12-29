import 'dart:io';
import 'package:tunomize/ui/core/album_accent.dart';
import 'dart:isolate';
import 'package:flutter/services.dart';
import 'package:tunomize/data/services/tag_file.dart';
import 'package:tunomize/data/repositories/playback_repository.dart';
import 'package:tunomize/ui/core/playback_motion.dart';
import 'package:tunomize/ui/playlists/playlist_view_model.dart';
import 'queue_screen.dart';
import 'player_metadata.dart';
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

enum VisualStyle { off, bars, wave, dots, waveform }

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
  double panelFraction = .52;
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
    final black =
        Option.amoled.enabled &&
        Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            black ? Colors.black : colors.primaryContainer,
            colors.surface,
            black ? Colors.black : colors.secondaryContainer,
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
                  !black &&
                  Option.adaptivePlayer.enabled &&
                  Option.intensity.enabled)
                AnimatedSwitcher(
                  duration: motionDuration(context, 600),
                  layoutBuilder: (current, previous) => Stack(
                    fit: StackFit.expand,
                    children: [...previous, ?current],
                  ),
                  child: cover == null || cover.isEmpty
                      ? null
                      : Opacity(
                          key: ObjectKey(cover),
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
                              errorBuilder: (_, _, _) =>
                                  const SizedBox.shrink(),
                            ),
                          ),
                        ),
                ),
              if (!compact &&
                  !black &&
                  Option.adaptivePlayer.enabled &&
                  Option.intensity.enabled)
                const IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Colors.black26],
                      ),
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
                  layoutBuilder: (current, previous) => Stack(
                    fit: StackFit.expand,
                    children: [...previous, ?current],
                  ),
                  duration: motionDuration(context, 300),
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
                          filterQuality: FilterQuality.high,
                          errorBuilder: (_, _, _) => const Icon(Icons.album),
                        ),
                ),
              );
              final titleStyle =
                  (compact
                          ? theme.textTheme.titleMedium
                          : theme.textTheme.headlineSmall)
                      ?.copyWith(fontWeight: FontWeight.bold);
              final title = Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: compact
                    ? CrossAxisAlignment.start
                    : CrossAxisAlignment.center,
                children: [
                  if (song != null)
                    PlayerSongTitle(song, style: titleStyle)
                  else
                    OverflowLabel(
                      'Choose a song in Library',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: titleStyle,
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
                    icon: PlaybackIcon(playing: playing),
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
                          if (Option.compactArtwork.enabled)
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
                  if (song != null)
                    _Quality(key: ValueKey(song.path), path: song.path),
                  if (song != null &&
                      style != VisualStyle.off &&
                      style != VisualStyle.waveform)
                    _Visualizer(
                      key: ValueKey((_Visualizer, song.path)),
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
                          child: _SeekSurface(
                            key: ValueKey(song.path),
                            path: song.path,
                            enabled: style == VisualStyle.waveform,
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
                          ),
                        );
                      },
                    ),
                  controls,
                  if (playback != null && song != null) ...[
                    const SizedBox(height: 8),
                    const ShuffleChip(),
                  ],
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
                            icon: LikeIcon(playlists.isLiked(song)),
                            onPressed: () {
                              HapticFeedback.selectionClick();
                              playlists.toggleLiked(song);
                            },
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
                                VisualStyle.waveform => 'Waveform seek bar',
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
                          final wide = switch (Option.playerLayout.value) {
                            1 => false,
                            2 => box.maxWidth >= 540,
                            _ => box.maxWidth > box.maxHeight * 1.25,
                          };
                          final image = PageView(
                            controller: pages,
                            onPageChanged: (i) => setState(() => page = i),
                            children: [
                              Center(
                                child: GestureDetector(
                                  onHorizontalDragEnd: (event) {
                                    final speed = event.primaryVelocity ?? 0;
                                    if (speed.abs() < 180) return;
                                    HapticFeedback.selectionClick();
                                    speed < 0
                                        ? player.next()
                                        : player.previous();
                                  },
                                  child: AspectRatio(
                                    aspectRatio: 1,
                                    child: Padding(
                                      padding: const EdgeInsets.all(16),
                                      child: FutureBuilder<Color?>(
                                        future:
                                            !Option.adaptivePlayer.enabled ||
                                                cover == null ||
                                                cover.isEmpty
                                            ? null
                                            : coverColor(cover),
                                        builder: (_, sample) {
                                          final accent =
                                              Option.adaptivePlayer.enabled &&
                                                  cover != null
                                              ? sample.data ?? colors.primary
                                              : colors.primary;
                                          return Stack(
                                            fit: StackFit.expand,
                                            clipBehavior: Clip.none,
                                            children: [
                                              Positioned.fill(
                                                left: -16,
                                                right: -16,
                                                top: -16,
                                                bottom: -16,
                                                child: IgnorePointer(
                                                  child: TweenAnimationBuilder<double>(
                                                    tween: Tween(
                                                      end: playing ? 1.0 : 0.0,
                                                    ),
                                                    duration: motionDuration(
                                                      context,
                                                      420,
                                                    ),
                                                    curve: Curves.easeOutCubic,
                                                    builder: (_, energy, _) =>
                                                        PlaybackCanvas(
                                                          playing:
                                                              playing &&
                                                              page == 0,
                                                          period:
                                                              const Duration(
                                                                seconds: 9,
                                                              ),
                                                          painter: (phase) =>
                                                              _CoverLights(
                                                                phase,
                                                                accent,
                                                                colors.tertiary,
                                                                energy,
                                                                Option
                                                                    .amoled
                                                                    .enabled,
                                                                Option
                                                                    .corners
                                                                    .value
                                                                    .toDouble(),
                                                              ),
                                                        ),
                                                  ),
                                                ),
                                              ),
                                              song == null ||
                                                      motionDuration(context) ==
                                                          Duration.zero
                                                  ? art
                                                  : Hero(
                                                      tag: (
                                                        'playing-cover',
                                                        song.path,
                                                      ),
                                                      child: art,
                                                    ),
                                            ],
                                          );
                                        },
                                      ),
                                    ),
                                  ),
                                ),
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
                                        selectedTileColor: Theme.of(
                                          context,
                                        ).colorScheme.primaryContainer,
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
                          if (wide &&
                              theme.platform == TargetPlatform.windows &&
                              box.maxWidth >= 700) {
                            final available = box.maxWidth - 24;
                            final left = (available * panelFraction).clamp(
                              300.0,
                              available - 320,
                            );
                            return Row(
                              children: [
                                SizedBox(width: left, child: image),
                                MouseRegion(
                                  cursor: SystemMouseCursors.resizeColumn,
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onHorizontalDragUpdate: (event) => setState(
                                      () => panelFraction =
                                          (left + event.delta.dx).clamp(
                                            300.0,
                                            available - 320,
                                          ) /
                                          available,
                                    ),
                                    child: const SizedBox(
                                      width: 24,
                                      child: Center(
                                        child: SizedBox(
                                          height: 56,
                                          child: VerticalDivider(thickness: 3),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                Expanded(child: info),
                              ],
                            );
                          }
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

/// The light is confined to the margin around the cover. It never paints
/// over the image or reaches the rectangular clip of the page viewport.
class _CoverLights extends CustomPainter {
  _CoverLights(
    this.phase,
    this.accent,
    this.secondary,
    this.energy,
    this.amoled,
    this.radius,
  ) : super(repaint: phase);
  final Animation<double> phase;
  final Color accent, secondary;
  final double energy, radius;
  final bool amoled;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.shortestSide <= 36) return;
    final rect = (Offset.zero & size).deflate(16);
    final angle = phase.value * math.pi * 2;
    final strength = (amoled ? .55 : 1.0) * (.25 + .75 * energy);
    final light = Color.lerp(accent, Colors.white, .34)!;
    final paint = Paint()..style = PaintingStyle.stroke;
    final outline = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    // Concentric strokes taper to zero without clipping a blurred shadow.
    paint.shader = SweepGradient(
      colors: [light, accent, secondary, light, secondary, accent, light],
      transform: GradientRotation(angle),
    ).createShader(rect);
    for (var i = 0; i < 14; i++) {
      final falloff = 1 - i / 14;
      paint
        ..strokeWidth = 1.6
        ..color = Colors.white.withValues(
          alpha: strength * .38 * falloff * falloff,
        );
      canvas.drawRRect(outline.inflate(i.toDouble()), paint);
    }
    if (energy == 0) return;
    final path = Path()..addRRect(outline.inflate(4));
    final contour = path.computeMetrics().first;
    paint
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2
      ..color = Colors.white.withValues(alpha: strength * .94);
    for (var i = 0; i < 2; i++) {
      final start = contour.length * ((phase.value + i * .5) % 1);
      final end = start + contour.length * (.09 + .025 * math.sin(angle * 3));
      canvas.drawPath(contour.extractPath(start, end), paint);
      if (end > contour.length) {
        canvas.drawPath(contour.extractPath(0, end - contour.length), paint);
      }
    }
    paint
      ..shader = null
      ..style = PaintingStyle.fill;
    for (var i = 0; i < 24; i++) {
      final pulse = (1 + math.sin(angle * (3 + i % 3) + i * 2.4)) * .5;
      final tangent = contour.getTangentForOffset(
        contour.length * ((i / 24 + phase.value) % 1),
      )!;
      final point =
          tangent.position +
          Offset(tangent.vector.dy, -tangent.vector.dx) * (3 + 6 * pulse);
      paint.color = Color.lerp(
        light,
        Colors.white,
        pulse,
      )!.withValues(alpha: strength * pulse);
      canvas.drawCircle(point, .5 + 1.3 * pulse, paint);
    }
  }

  @override
  bool shouldRepaint(_CoverLights old) =>
      phase != old.phase ||
      accent != old.accent ||
      secondary != old.secondary ||
      energy != old.energy ||
      amoled != old.amoled ||
      radius != old.radius;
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
          valueListenable: widget.player.sourcePosition,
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
        case VisualStyle.waveform:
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

Future<String> _quality(String path) => Isolate.run(() {
  final format = path.split('.').last.toUpperCase();
  try {
    final tags = readLibraryMetadata(File(path));
    final rate = tags.sampleRate ?? 0;
    final bits = tags.bitrate ?? 0;
    return [
      format,
      if (rate > 0) '${rate / 1000} kHz',
      if (bits > 0) '${bits > 10000 ? (bits / 1000).round() : bits} kbps',
    ].join(' · ');
  } catch (_) {
    return format;
  }
});

class _Quality extends StatefulWidget {
  const _Quality({super.key, required this.path});
  final String path;
  @override
  State<_Quality> createState() => _QualityState();
}

class _QualityState extends State<_Quality> {
  late final quality = _quality(widget.path);
  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: quality,
    builder: (_, snapshot) => Text(
      snapshot.data ?? '',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.labelSmall,
    ),
  );
}

class _SeekSurface extends StatefulWidget {
  const _SeekSurface({
    super.key,
    required this.path,
    required this.enabled,
    required this.child,
  });
  final String path;
  final bool enabled;
  final Slider child;
  @override
  State<_SeekSurface> createState() => _SeekState();
}

class _SeekState extends State<_SeekSurface> {
  late final envelope = loadEnvelope(widget.path);
  bool dragging = false;
  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => setState(() => dragging = true),
      onPointerCancel: (_) => setState(() => dragging = false),
      onPointerUp: (_) => setState(() => dragging = false),
      child: TweenAnimationBuilder<double>(
        duration: motionDuration(context, 120),
        tween: Tween(end: dragging ? 8.0 : 4.0),
        builder: (context, height, child) => SliderTheme(
          data: SliderTheme.of(context).copyWith(trackHeight: height),
          child: child!,
        ),
        child: _wave(context),
      ),
    );
  }

  Widget _wave(BuildContext context) {
    if (!widget.enabled) return widget.child;
    final theme = Theme.of(context).colorScheme;
    return FutureBuilder(
      future: envelope,
      builder: (_, snapshot) {
        final data = snapshot.data;
        if (data == null || data.levels.isEmpty) return widget.child;
        return CustomPaint(
          painter: _WaveSeek(
            data,
            widget.child.value / widget.child.max,
            theme.primary,
          ),
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: Colors.transparent,
              inactiveTrackColor: Colors.transparent,
            ),
            child: widget.child,
          ),
        );
      },
    );
  }
}

class _WaveSeek extends CustomPainter {
  _WaveSeek(this.data, this.position, this.color);
  final FrameEnvelope data;
  final double position;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final width = size.width - 48;
    for (double x = 0; x < width; x += 4) {
      final level = data.levels[(x / width * data.levels.length).floor()];
      final h = 2 + level / 255 * 14;
      paint.color = x / width <= position ? color : color.withValues(alpha: .3);
      canvas.drawLine(
        Offset(x + 24, size.height / 2 - h),
        Offset(x + 24, size.height / 2 + h),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_WaveSeek old) =>
      old.position != position || old.color != color || old.data != data;
}
