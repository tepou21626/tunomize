import 'package:tunomize/ui/home/widgets/play_pause_shortcut.dart';
import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'dart:convert';
import 'dart:math';
import 'package:material_ui/material_ui.dart';
import 'package:tunomize/ui/core/dialog_heading.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tunomize/data/repositories/playback_repository.dart';
import 'package:tunomize/data/services/studio_preview.dart';
import 'package:tunomize/data/repositories/tracks_repository.dart';
import 'package:tunomize/domain/models/song_clip.dart';
import 'package:tunomize/domain/models/track.dart';

import 'dart:io';
import 'dart:async';
import 'package:file_picker/file_picker.dart';
import 'package:tunomize/data/services/clip_audio.dart';
import 'package:tunomize/data/repositories/playlists_repository.dart';
import 'package:tunomize/data/services/lyrics_file.dart';
import 'package:tunomize/domain/lyrics.dart';
import 'package:tunomize/ui/core/desktop_hover.dart';
import 'package:tunomize/ui/core/hover_text.dart';
import 'package:tunomize/ui/core/section_title.dart';
part 'clips_screen.dart';
part 'clip_card.dart';
part 'clip_tools.dart';
part 'clip_games.dart';

const _clipsKey = 'likedClips.v1';
final _clipRevision = ValueNotifier(0);
List<SongClip> _readClips(SharedPreferences prefs) {
  final clips = <SongClip>[];
  for (final raw in prefs.getStringList(_clipsKey) ?? <String>[]) {
    try {
      if (jsonDecode(raw) case [
        String path,
        int a,
        int b,
      ] when a >= 0 && b > a) {
        clips.add((path: path, start: a, end: b));
      }
    } on FormatException {
      continue;
    }
  }
  return clips;
}

String _time(int ms) {
  final fraction = (ms % 1000).toString().padLeft(3, '0');
  return '${ms ~/ 60000}:${(ms ~/ 1000 % 60).toString().padLeft(2, '0')}.${ms % 100 == 0 ? fraction[0] : fraction}';
}

int? _parseTime(String text) {
  final match = RegExp(
    r'^(?:(\d{1,6}):)?(\d{1,6})(?:[.,](\d{1,3}))?$',
  ).firstMatch(text.trim());
  if (match == null) return null;
  final seconds = int.parse(match[2]!);
  if (match[1] != null && seconds >= 60) return null;
  return (int.parse(match[1] ?? '0') * 60 + seconds) * 1000 +
      int.parse((match[3] ?? '').padRight(3, '0'));
}

class _Boundary extends StatelessWidget {
  const _Boundary(this.name, this.value, this.low, this.high, this.change);
  final String name;
  final int value, low, high;
  final ValueChanged<int> change;

  Future<void> edit(BuildContext context) async {
    final form = GlobalKey<FormState>();
    var text = _time(value);
    final result = await showDialog<int>(
      context: context,
      builder: (dialog) {
        void apply() {
          if (form.currentState!.validate()) {
            Navigator.pop(dialog, _parseTime(text));
          }
        }

        return AlertDialog(
          scrollable: true,
          title: Text('Set ${name.toLowerCase()} time'),
          content: Form(
            key: form,
            child: TextFormField(
              initialValue: text,
              autofocus: true,
              selectAllOnFocus: true,
              decoration: const InputDecoration(
                labelText: 'Time',
                helperText: 'Minutes:seconds.mmm or seconds',
                helperMaxLines: 2,
                errorMaxLines: 3,
              ),
              onChanged: (s) => text = s,
              onFieldSubmitted: (_) => apply(),
              validator: (s) {
                final ms = _parseTime(s ?? '');
                if (ms == null) return 'Enter a time like 1:23.450 or 83.45';
                if (ms < low || ms > high) {
                  return 'Choose a time from ${_time(low)} to ${_time(high)}';
                }
                return null;
              },
            ),
          ),
          buttonPadding: const EdgeInsets.symmetric(horizontal: 12),
          actionsOverflowButtonSpacing: 8,
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Cancel'),
            ),
            FilledButton(onPressed: apply, child: const Text('Apply')),
          ],
        );
      },
    );
    if (context.mounted && result != null && result != value) change(result);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 6),
          Text(name, style: theme.textTheme.labelMedium),
          Row(
            spacing: 6,
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: '$name earlier by 0.1 s',
                onPressed: value <= low
                    ? null
                    : () => change(max(low, value - 100)),
                icon: const Icon(Icons.remove),
              ),
              Flexible(
                child: TextButton(
                  onPressed: () => edit(context),
                  child: Text(
                    _time(value),
                    maxLines: 1,
                    style: const TextStyle(
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: '$name later by 0.1 s',
                onPressed: value >= high
                    ? null
                    : () => change(min(high, value + 100)),
                icon: const Icon(Icons.add),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TrimTimeline extends StatefulWidget {
  const _TrimTimeline(
    this.clip,
    this.total,
    this.change,
    this.cursor,
    this.clipMode,
    this.seek, {
    this.wave,
    super.key,
  });
  final ClipWave? wave;
  final int cursor;
  final bool clipMode;
  final ValueChanged<int> seek;
  final SongClip clip;
  final int total;
  final void Function(int, int) change;
  @override
  State<_TrimTimeline> createState() => _TrimTimelineState();
}

class _TrimTimelineState extends State<_TrimTimeline> {
  // Freeze the ruler during a drag so the handle stays under the finger.
  SongClip? anchor;
  double offset = 0;
  int? scrub;
  int? window;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final clip = widget.clip;
    final base = anchor ?? clip;
    final margin = max(1000, (base.end - base.start) ~/ 3);
    final length = base.end - base.start;
    final span = (window ?? length + 2 * margin).clamp(length, widget.total);
    final low = (base.start - (span - length) ~/ 2).clamp(
      0,
      widget.total - span,
    );
    final high = low + span;
    final gap = min(widget.total, 1000);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth - 80;
        double x(int time) => 40 + width * (time - low) / (high - low);
        final left = x(clip.start);
        final right = x(clip.end);
        void release() => setState(() => anchor = null);
        Widget handle(bool first) {
          final label = first ? 'Trim start' : 'Trim end';
          return Positioned(
            left: first ? left - 40 : right,
            top: 18,
            bottom: 22,
            width: 40,
            child: MouseRegion(
              cursor: SystemMouseCursors.resizeLeftRight,
              child: GestureDetector(
                key: ValueKey(label),
                behavior: HitTestBehavior.opaque,
                dragStartBehavior: DragStartBehavior.down,
                onHorizontalDragStart: (_) {
                  anchor = clip;
                  offset = 0;
                },
                onHorizontalDragUpdate: (details) {
                  offset += details.delta.dx;
                  final delta = (offset * (high - low) / width).round();
                  final origin = anchor!;
                  if (first) {
                    widget.change(
                      (origin.start + delta).clamp(low, origin.end - gap),
                      origin.end,
                    );
                  } else {
                    widget.change(
                      origin.start,
                      (origin.end + delta).clamp(origin.start + gap, high),
                    );
                  }
                },
                onHorizontalDragCancel: release,
                onHorizontalDragEnd: (_) => release(),
                child: Align(
                  alignment: first
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: Container(
                    width: 26,
                    height: 60,
                    decoration: BoxDecoration(
                      color: colors.primary,
                      borderRadius: BorderRadius.horizontal(
                        left: Radius.circular(first ? 9 : 0),
                        right: Radius.circular(first ? 0 : 9),
                      ),
                    ),
                    child: Icon(
                      Icons.drag_indicator,
                      size: 19,
                      color: colors.onPrimary,
                      semanticLabel: label,
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        final ms = scrub ?? widget.cursor;
        final progress = ((ms - clip.start) / (clip.end - clip.start)).clamp(
          0.0,
          1.0,
        );
        final marker = x(ms.clamp(low, high));
        int timeAt(double dx) {
          final time = low + ((dx - 40) / width * (high - low)).round();
          return widget.clipMode
              ? time.clamp(clip.start, clip.end - 1)
              : time.clamp(low, min(high, widget.total - 1));
        }

        return Column(
          children: [
            Row(
              spacing: 8,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  tooltip: 'Zoom out',
                  icon: const Icon(Icons.zoom_out),
                  onPressed: span == widget.total
                      ? null
                      : () => setState(
                          () => window = min(widget.total, span * 2),
                        ),
                ),
                Flexible(
                  child: TextButton(
                    onPressed: () => setState(
                      () =>
                          window = span == widget.total ? length : widget.total,
                    ),
                    child: FittedBox(
                      child: Text(
                        span == widget.total ? 'Fit clip' : 'Full song',
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Zoom in',
                  icon: const Icon(Icons.zoom_in),
                  onPressed: span == length
                      ? null
                      : () => setState(() => window = max(length, span ~/ 2)),
                ),
              ],
            ),
            Container(
              height: 108,
              decoration: BoxDecoration(
                color: colors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Stack(
                children: [
                  if (widget.wave case final wave?)
                    Positioned(
                      left: 40,
                      right: 40,
                      top: 22,
                      bottom: 22,
                      child: CustomPaint(
                        painter: _WavePainter(wave, low, span, colors.primary),
                      ),
                    ),
                  Positioned(
                    left: 40,
                    right: 40,
                    top: 5,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (var i = 0; i <= 40; i++)
                          Container(
                            width: 1,
                            height: i % 5 == 0 ? 11 : 4,
                            color: colors.outline,
                          ),
                      ],
                    ),
                  ),
                  Positioned(
                    left: left,
                    width: right - left,
                    top: 22,
                    height: 60,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.primaryContainer,
                        border: Border.symmetric(
                          horizontal: BorderSide(
                            color: colors.primary,
                            width: 3,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: left,
                    width: right - left,
                    top: 26,
                    height: 52,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        LinearProgressIndicator(
                          value: progress,
                          minHeight: 52,
                          color: colors.primary.withAlpha(50),
                          backgroundColor: Colors.transparent,
                          semanticsLabel: 'Clip progress',
                        ),
                        FittedBox(
                          child: Text(
                            _time(
                              scrub == null && !widget.clipMode
                                  ? clip.end - clip.start
                                  : ms,
                            ),
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  color: colors.onPrimaryContainer,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    left: 10,
                    right: 10,
                    bottom: 3,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (final time in [low, high])
                          Flexible(
                            child: FittedBox(
                              child: Text(
                                _time(time),
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Positioned.fill(
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        dragStartBehavior: DragStartBehavior.down,
                        onTapUp: (d) => widget.seek(timeAt(d.localPosition.dx)),
                        onHorizontalDragUpdate: (d) =>
                            setState(() => scrub = timeAt(d.localPosition.dx)),
                        onHorizontalDragCancel: () =>
                            setState(() => scrub = null),
                        onHorizontalDragEnd: (_) {
                          final target = scrub;
                          setState(() => scrub = null);
                          if (target != null) widget.seek(target);
                        },
                      ),
                    ),
                  ),
                  handle(true),
                  handle(false),
                  Positioned(
                    left: marker - 9,
                    top: 0,
                    height: 85,
                    width: 18,
                    child: IgnorePointer(
                      child: Column(
                        children: [
                          Icon(
                            ms < low
                                ? Icons.arrow_left
                                : ms > high
                                ? Icons.arrow_right
                                : Icons.arrow_drop_down_circle,
                            key: const ValueKey('Timeline cursor'),
                            size: 18,
                            color: colors.onSurface,
                          ),
                          Expanded(
                            child: Container(width: 3, color: colors.onSurface),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Playhead extends StatelessWidget {
  const _Playhead(this.clip, this.audio);
  final SongClip clip;
  final StudioPreview? audio;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final length = clip.end - clip.start;
    return StreamBuilder<Duration>(
      stream: audio?.loading == false ? audio?.positions : null,
      builder: (context, snapshot) {
        final ms = (snapshot.data?.inMilliseconds ?? clip.start).clamp(
          clip.start,
          clip.end,
        );
        final progress = (ms - clip.start) / length;
        return Column(
          children: [
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 6,
                children: [
                  Text(
                    audio == null ? 'Clip length' : _time(ms),
                    style: theme.textTheme.labelLarge,
                  ),
                  Text(
                    audio == null ? _time(length) : 'End ${_time(clip.end)}',
                    style: theme.textTheme.labelLarge,
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 20,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  LinearProgressIndicator(
                    value: progress,
                    borderRadius: BorderRadius.circular(4),
                    semanticsLabel: 'Clip progress',
                  ),
                  Align(
                    alignment: Alignment(progress * 2 - 1, 0),
                    child: Container(
                      width: 4,
                      height: 16,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

List<SongClip> _songClips(List<SongClip> clips, String? path) =>
    clips.where((clip) => clip.path == path).toList()..sort((a, b) {
      final byStart = a.start.compareTo(b.start);
      return byStart != 0 ? byStart : a.end.compareTo(b.end);
    });

Future<void> showClips(BuildContext context) async {
  final player = context.read<PlaybackRepository>();
  final current = player.currentTrack.value?.clone();
  if (current != null) {
    if (player.activeTrackDuration.value > Duration.zero) {
      current.duration = player.activeTrackDuration.value;
    }
  }
  final total = current?.duration.inMilliseconds ?? 0;
  final loop = player.loop.value;
  final active = player.currentClip;
  var start =
      (loop?.$1.inMilliseconds ??
              active?.start ??
              player.activeTrackPosition.value.inMilliseconds)
          .clamp(0, max(0, total - 1000))
          .toInt();
  int end = (loop?.$2?.inMilliseconds ?? active?.end ?? start + 15000).clamp(
    start,
    total,
  );
  if (end <= start) end = total;
  final prefs = await SharedPreferences.getInstance();
  final clips = _readClips(prefs);
  if (!context.mounted) return;
  StudioPreview? preview;
  SongClip? selected;
  ({SongClip? clip, int position})? paused;
  var cursor = start;
  Future<ClipWave>? analysis;
  final timelineKey = GlobalKey();

  bool listening() => selected == null && preview?.active == true;
  final host = context;
  void stopPreview() {
    if (preview?.active == true) preview!.pause();
  }

  await showDialog<void>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (context, update) {
        void save(List<SongClip> next) async {
          final removed = clips.where((c) => !next.contains(c)).toList();
          final ok = await prefs.setStringList(_clipsKey, [
            for (final c in next) jsonEncode([c.path, c.start, c.end]),
          ]);
          if (ok) {
            for (final c in removed) {
              await prefs.remove('clip.details.${_id(c)}');
              await prefs.remove('wins.${_id(c)}');
            }
            _clipRevision.value++;
          }
          if (!context.mounted) return;
          if (ok) {
            update(() {
              clips
                ..clear()
                ..addAll(next);
            });
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Could not save clips')),
            );
          }
        }

        Track? resolve(SongClip c) {
          return c.path == current?.path && c.end <= total ? current : null;
        }

        String clipTitle(SongClip clip) {
          final name = _Details(prefs, clip).name;
          return name.isNotEmpty
              ? name
              : resolve(clip)?.title ?? clip.path.split(RegExp(r'[/\\]')).last;
        }

        bool playing(SongClip c) => selected == c && preview?.active == true;
        void toggle(SongClip c) {
          final resume = paused;
          paused = null;
          if (playing(c)) {
            stopPreview();
            return;
          }
          final audio = preview ??= host.read<StudioPreview>();
          if (listening()) {
            stopPreview();
            cursor = audio.position.inMilliseconds.clamp(0, total);
          }
          selected = c;
          audio.play(
            c.path,
            0,
            clip: resume != null && resume.clip == c
                ? (path: c.path, start: resume.position, end: c.end)
                : c,
          );
          update(() {});
        }

        final songClips = _songClips(clips, current?.path);
        final playable = [
          for (final c in songClips)
            if (resolve(c) case final song?) (song, c),
        ];
        final draft = (path: current?.path ?? '', start: start, end: end);
        final gap = min(total, 1000);
        void listen(int from) {
          paused = null;
          final audio = preview ??= host.read<StudioPreview>();
          selected = null;
          cursor = from >= total ? 0 : from;
          audio.play(
            current!.path,
            0,
            clip: (path: current.path, start: cursor, end: total),
          );
          update(() {});
        }

        void setRange(int a, int b) {
          paused = null;
          if (!listening()) stopPreview();
          update(() {
            start = a;
            end = b;
          });
        }

        void transport({bool? song}) {
          if (preview?.active == true) {
            stopPreview();
            final position = preview!.position.inMilliseconds;
            update(() {
              if (selected == null || selected == draft) {
                cursor = position.clamp(0, total);
              }
              final clip = selected;
              if (clip == null ||
                  (position >= clip.start && position < clip.end)) {
                paused = (clip: clip, position: position);
              }
            });
          } else if (song ?? (paused != null && paused!.clip == null)) {
            listen(cursor);
          } else {
            toggle(song == null ? paused?.clip ?? draft : draft);
          }
        }

        return CallbackShortcuts(
          bindings: {
            if (current != null && total > 0)
              const PlayPauseShortcut(): () => transport(),
          },
          child: Focus(
            autofocus: true,
            child: ListenableBuilder(
              listenable: Listenable.merge([preview]),
              builder: (context, _) => AlertDialog(
                insetPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 16,
                ),
                titlePadding: const EdgeInsets.fromLTRB(20, 12, 12, 0),
                title: const DialogHeading(
                  SectionTitle('Clip editor', Icons.content_cut_rounded),
                ),
                contentPadding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                content: SizedBox(
                  width: 480,
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (current != null && total > 0) ...[
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  current.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                              ),
                              IconButton(
                                tooltip: 'Random',
                                icon: const Icon(Icons.shuffle),
                                onPressed: () {
                                  final c = randomClip(current);
                                  stopPreview();
                                  cursor = c.start;
                                  setRange(c.start, c.end);
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),

                          StreamBuilder<Duration>(
                            key: ValueKey((
                              listening(),
                              playing(draft),
                              cursor,
                            )),
                            stream:
                                (listening() || playing(draft)) &&
                                    !preview!.loading
                                ? preview!.positions
                                : null,
                            builder: (context, snapshot) {
                              final here =
                                  (snapshot.data?.inMilliseconds ??
                                          (playing(draft)
                                              ? preview!.position.inMilliseconds
                                              : cursor))
                                      .clamp(0, total);
                              return Column(
                                children: [
                                  Row(
                                    children: [
                                      IconButton.filled(
                                        tooltip: preview?.active == true
                                            ? 'Pause playback'
                                            : 'Listen to song',
                                        icon: Icon(
                                          preview?.active == true
                                              ? Icons.pause
                                              : Icons.play_arrow,
                                        ),
                                        onPressed: () => transport(song: true),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment: Alignment.centerLeft,
                                          child: Text(
                                            '${_time(here)} / ${_time(total)}',
                                            style: Theme.of(
                                              context,
                                            ).textTheme.titleMedium,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  FutureBuilder(
                                    future: analysis,
                                    builder: (_, snapshot) => _TrimTimeline(
                                      wave: snapshot.data,
                                      key: timelineKey,
                                      draft,
                                      total,
                                      setRange,
                                      here,
                                      playing(draft),
                                      (target) {
                                        if (listening() || playing(draft)) {
                                          preview!.seek(
                                            Duration(milliseconds: target),
                                          );
                                        }
                                        if (!playing(draft)) {
                                          update(() {
                                            paused = null;
                                            cursor = target;
                                          });
                                        }
                                      },
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: FilledButton.tonal(
                                          style: FilledButton.styleFrom(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                            ),
                                          ),
                                          onPressed: here > total - gap
                                              ? null
                                              : () => setRange(
                                                  here,
                                                  here + gap <= end
                                                      ? end
                                                      : min(
                                                          total,
                                                          here + end - start,
                                                        ),
                                                ),
                                          child: const Text(
                                            'Start here',
                                            textAlign: TextAlign.center,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: FilledButton.tonal(
                                          style: FilledButton.styleFrom(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                            ),
                                          ),
                                          onPressed: here < start + gap
                                              ? null
                                              : () => setRange(start, here),
                                          child: const Text(
                                            'End here',
                                            textAlign: TextAlign.center,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: 14),
                          Center(
                            child: Text(
                              '${_time(start)} – ${_time(end)}',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                          const SizedBox(height: 16),
                          ExpansionTile(
                            childrenPadding: const EdgeInsets.only(bottom: 16),
                            tilePadding: EdgeInsets.zero,
                            title: const Text('Fine-tune'),
                            children: [
                              const Text(
                                'Tap a time to edit or adjust by 0.1 s.',
                              ),
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 12,
                                runSpacing: 12,
                                children: [
                                  _Boundary(
                                    'Start',
                                    start,
                                    0,
                                    end - gap,
                                    (v) => setRange(v, end),
                                  ),
                                  _Boundary(
                                    'End',
                                    end,
                                    start + gap,
                                    total,
                                    (v) => setRange(start, v),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const Divider(height: 32),
                          Wrap(
                            spacing: 12,
                            runSpacing: 8,
                            children: [
                              for (final seconds in [15, 30, 60])
                                ActionChip(
                                  mouseCursor: WidgetStateMouseCursor.clickable,
                                  label: Text('Save last ${seconds}s'),
                                  onPressed: () {
                                    if (player.currentTrack.value?.path !=
                                        current.path) {
                                      _notice(
                                        context,
                                        'Reopen the editor for the new song.',
                                      );
                                      return;
                                    }
                                    final endMs = player
                                        .activeTrackPosition
                                        .value
                                        .inMilliseconds
                                        .clamp(0, total);
                                    if (endMs == 0) {
                                      _notice(
                                        context,
                                        'Play some of the song first.',
                                      );
                                      return;
                                    }
                                    final c = (
                                      path: current.path,
                                      start: max(0, endMs - seconds * 1000),
                                      end: endMs,
                                    );
                                    setRange(c.start, c.end);
                                    if (!clips.contains(c)) save([c, ...clips]);
                                  },
                                ),
                              if (active != null)
                                ActionChip(
                                  mouseCursor: WidgetStateMouseCursor.clickable,
                                  label: const Text('Continue full song'),
                                  onPressed: () {
                                    stopPreview();
                                    player.continueSong();
                                    Navigator.pop(dialog);
                                  },
                                ),
                              if (analysis == null)
                                ActionChip(
                                  mouseCursor: WidgetStateMouseCursor.clickable,
                                  label: const Text('Load waveform'),
                                  onPressed: () => update(
                                    () => analysis = waveform(current.path),
                                  ),
                                ),
                            ],
                          ),
                          if (analysis != null)
                            FutureBuilder(
                              future: analysis,
                              builder: (context, s) {
                                if (s.hasError) {
                                  return const Text(
                                    'Waveform unavailable for this format or size.',
                                  );
                                }
                                if (!s.hasData) {
                                  return const LinearProgressIndicator();
                                }
                                return TextButton(
                                  onPressed: () {
                                    final a = snapBeat(start, s.data!.beats),
                                        b = min(
                                          total,
                                          snapBeat(end, s.data!.beats),
                                        );
                                    if (a == start && b == end) {
                                      _notice(
                                        context,
                                        'No closer beat within 0.2 seconds.',
                                      );
                                    }
                                    if (b - a >= min(1000, total)) {
                                      setRange(a, b);
                                    }
                                  },
                                  child: const Text(
                                    'Snap edges to nearby beats',
                                  ),
                                );
                              },
                            ),
                        ] else
                          const Text(
                            'Load a song in the player to create a clip.',
                          ),
                        const SizedBox(height: 16),
                        if (preview?.error case final message?) Text(message),
                        if (current != null) ...[
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            spacing: 12,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              SectionTitle(
                                'Clips from this song',
                                Icons.content_cut_rounded,
                                count: songClips.length,
                                alternate: true,
                              ),
                              if (playable.isNotEmpty)
                                TextButton.icon(
                                  icon: const Icon(Icons.play_arrow),
                                  onPressed: () {
                                    stopPreview();
                                    Navigator.pop(dialog);
                                    player.playClips(playable);
                                  },
                                  label: const Text('Play all clips'),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          if (songClips.isEmpty)
                            const Text('No saved clips for this song yet.'),
                          for (final c in songClips)
                            _ClipCard(
                              available: resolve(c) != null,
                              active: playing(c),
                              child: ListTile(
                                mouseCursor: resolve(c) == null
                                    ? SystemMouseCursors.basic
                                    : SystemMouseCursors.click,
                                leading: _ClipIcon(
                                  available: resolve(c) != null,
                                  active: playing(c),
                                  preview: true,
                                ),
                                title: HoverText(
                                  clipTitle(c),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    HoverText(
                                      '${resolve(c)?.artist ?? "Unavailable"} · ${_time(c.start)} – ${_time(c.end)}',
                                    ),
                                    if (playing(c) && c != draft)
                                      _Playhead(c, preview),
                                  ],
                                ),
                                onTap: resolve(c) == null
                                    ? null
                                    : () => toggle(c),
                                trailing: IconButton(
                                  tooltip: 'Remove clip',
                                  icon: const Icon(Icons.favorite),
                                  onPressed: () {
                                    if (playing(c)) stopPreview();
                                    save([...clips]..remove(c));
                                  },
                                ),
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                ),
                actionsAlignment: MainAxisAlignment.center,
                buttonPadding: const EdgeInsets.symmetric(horizontal: 16),
                actionsOverflowAlignment: OverflowBarAlignment.center,
                actionsOverflowButtonSpacing: 12,
                actionsPadding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                actions: [
                  if (current != null && total > 0)
                    FilledButton.tonalIcon(
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                      ),
                      icon: Icon(
                        preview?.active == true
                            ? Icons.pause
                            : Icons.play_arrow,
                      ),
                      onPressed: () => transport(song: false),
                      label: Text(
                        preview?.active == true
                            ? (listening() ? 'Pause song' : 'Pause clip')
                            : paused?.clip == draft
                            ? 'Resume clip'
                            : 'Play clip',
                      ),
                    ),
                  if (current != null && total > 0)
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                      ),
                      icon: const Icon(Icons.favorite),
                      label: Text(
                        clips.contains(draft) ? 'Saved' : 'Save clip',
                      ),
                      onPressed: clips.contains(draft)
                          ? null
                          : () => save([draft, ...clips]),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
  await preview?.reset();
}
