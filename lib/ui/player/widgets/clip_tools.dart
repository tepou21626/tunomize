part of 'clips_dialog.dart';

void _notice(BuildContext context, String text) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}

String _id(SongClip c) => jsonEncode([c.path, c.start, c.end]);
void instantClip(BuildContext context) {
  final p = context.read<PlaybackRepository>();
  final song = p.currentTrack.value;
  final end = p.activeTrackPosition.value.inMilliseconds;
  if (song == null || end <= 0) {
    _notice(context, 'Play some of the song first.');
    return;
  }
  _saveClip(context, (path: song.path, start: max(0, end - 15000), end: end));
}

Future<void> _saveClip(BuildContext context, SongClip c) async {
  final prefs = await SharedPreferences.getInstance();
  final clips = _readClips(prefs);
  if (!clips.contains(c)) clips.insert(0, c);
  final saved = await prefs.setStringList(_clipsKey, clips.map(_id).toList());
  _clipRevision.value++;
  if (context.mounted) {
    _notice(context, saved ? 'Clip saved' : 'Could not save clip');
  }
}

Future<void> clipLyrics(
  BuildContext context,
  String path,
  List<Lyric> lines,
  int first,
) async {
  final player = context.read<PlaybackRepository>();
  final total = player.activeTrackDuration.value.inMilliseconds;
  final last = await showDialog<int>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: const DialogHeading(Text('Clip through which line?')),
      children: [
        for (int i = first; i < lines.length; i++)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, i),
            child: Text(lines[i].text),
          ),
      ],
    ),
  );
  if (last == null || !context.mounted) return;
  final start = max(0, lines[first].time.inMilliseconds);
  final end = last + 1 < lines.length
      ? min(total, lines[last + 1].time.inMilliseconds)
      : total;
  if (end <= start) {
    _notice(context, 'Lyrics are outside the song.');
    return;
  }
  await _saveClip(context, (path: path, start: start, end: end));
}

class _WavePainter extends CustomPainter {
  _WavePainter(this.wave, this.start, this.span, this.color);
  final ClipWave wave;
  final int start, span;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (int x = 0; x < size.width; x++) {
      final a = ((start + span * x / size.width) / 10).floor();
      final b = min(
        wave.peaks.length,
        ((start + span * (x + 1) / size.width) / 10).ceil(),
      );
      double peak = 0;
      for (int i = a; i < b; i++) {
        peak = max(peak, wave.peaks[i]);
      }
      final y = size.height / 2;
      canvas.drawLine(
        Offset(x.toDouble(), y * (1 - peak)),
        Offset(x.toDouble(), y * (1 + peak)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) =>
      old.wave != wave ||
      old.start != start ||
      old.span != span ||
      old.color != color;
}

class ClipMarkers extends StatefulWidget {
  const ClipMarkers({
    super.key,
    required this.child,
    required this.path,
    required this.total,
  });
  final String? path;
  final int total;
  final Widget child;
  @override
  State<ClipMarkers> createState() => _ClipMarkersState();
}

class _ClipMarkersState extends State<ClipMarkers> {
  final prefs = SharedPreferences.getInstance();
  List<SongClip> clips = [];
  final names = <SongClip, String>{};
  @override
  void didUpdateWidget(ClipMarkers oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) {
      clips = [];
      load();
    }
  }

  @override
  void initState() {
    super.initState();
    _clipRevision.addListener(load);
    load();
  }

  Future<void> load() async {
    final store = await prefs;
    if (!mounted) return;
    setState(() {
      clips = _songClips(_readClips(store), widget.path);
      names.clear();
      for (final clip in clips) {
        names[clip] = _Details(store, clip).name;
      }
    });
  }

  @override
  void dispose() {
    _clipRevision.removeListener(load);
    super.dispose();
  }

  String range(SongClip c) => '${_time(c.start)} – ${_time(c.end)}';

  void open(PlaybackRepository player, List<SongClip> choices) {
    final song = player.currentTrack.value?.clone();
    if (song == null || song.path != widget.path) return;
    song.duration = Duration(milliseconds: widget.total);
    showDialog<void>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: DialogHeading(
          SectionTitle(
            'Clips from this song',
            Icons.content_cut_rounded,
            count: choices.length,
          ),
        ),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(song.title, style: Theme.of(dialog).textTheme.titleMedium),
                const SizedBox(height: 8),
                for (final c in choices)
                  _ClipCard(
                    active: false,
                    available: true,
                    child: ListTile(
                      mouseCursor: SystemMouseCursors.click,
                      leading: const _ClipIcon(active: false, available: true),
                      title: HoverText(
                        names[c]?.isNotEmpty == true ? names[c]! : range(c),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: names[c]?.isNotEmpty == true
                          ? Text(range(c))
                          : null,
                      onTap: () {
                        Navigator.pop(dialog);
                        player.playClips([(song, c)]);
                      },
                      trailing: IconButton(
                        tooltip: 'Add clip to queue',
                        icon: const Icon(Icons.playlist_add_rounded),
                        onPressed: () {
                          Navigator.pop(dialog);
                          player.enqueueClip(song, c);
                        },
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.total;
    if (total <= 0 || clips.isEmpty) return widget.child;
    final player = context.read<PlaybackRepository?>();
    if (player == null || player.currentClip != null) return widget.child;
    final playable = clips.where((c) => c.end <= total).toList();
    if (playable.isEmpty) return widget.child;
    return Row(
      children: [
        Expanded(
          child: Stack(
            children: [
              widget.child,
              // Keep the slider thumb and track free for normal seeking.
              Positioned(
                left: 6,
                right: 6,
                bottom: 0,
                height: 8,
                child: LayoutBuilder(
                  builder: (context, box) {
                    final scale = box.maxWidth / total;
                    double width(SongClip c) =>
                        min(box.maxWidth, max(8.0, (c.end - c.start) * scale));
                    double left(SongClip c) =>
                        (c.start * scale).clamp(0.0, box.maxWidth - width(c));
                    return Stack(
                      children: [
                        for (final c in playable)
                          Positioned(
                            left: left(c),
                            width: width(c),
                            top: 0,
                            bottom: 0,
                            child: Tooltip(
                              message: 'Open clip ${range(c)}',
                              child: MouseRegion(
                                cursor: SystemMouseCursors.click,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () => open(player, [
                                    for (final other in playable)
                                      if (left(other) < left(c) + width(c) &&
                                          left(c) < left(other) + width(other))
                                        other,
                                  ]),
                                  child: Align(
                                    alignment: Alignment.bottomCenter,
                                    child: Container(
                                      height: 4,
                                      margin: const EdgeInsets.only(bottom: 1),
                                      decoration: BoxDecoration(
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.tertiary,
                                        borderRadius: BorderRadius.circular(2),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 24,
          width: 36,
          child: IconButton(
            tooltip: 'Clips from this song',
            mouseCursor: SystemMouseCursors.click,
            padding: EdgeInsets.zero,
            iconSize: 18,
            icon: const Icon(Icons.playlist_play_rounded),
            onPressed: () => open(player, playable),
          ),
        ),
      ],
    );
  }
}

typedef _Entry = (Track, SongClip);

class _Details {
  _Details(SharedPreferences p, SongClip c) : key = 'clip.details.${_id(c)}' {
    final values = p.getStringList(key);
    if (values == null || values.length != 8) return;
    name = values[0];
    tags = values[1];
    lists = values[2];
    double value(int i) => double.parse(values[i]);
    fx = (
      speed: value(3),
      fadeIn: value(4),
      fadeOut: value(5),
      room: value(6),
      bass: value(7),
    );
  }
  final String key;
  String name = '', tags = '', lists = '';
  ClipFx fx = dry;
  Future<bool> save(SharedPreferences p) => p.setStringList(key, [
    name.trim(),
    tags.trim(),
    lists.trim(),
    for (final v in [fx.speed, fx.fadeIn, fx.fadeOut, fx.room, fx.bass])
      v.toString(),
  ]);
}

Future<void> _details(
  BuildContext context,
  SharedPreferences prefs,
  SongClip clip,
) async {
  final d = _Details(prefs, clip);
  var speed = d.fx.speed,
      fadeIn = d.fx.fadeIn,
      fadeOut = d.fx.fadeOut,
      room = d.fx.room,
      bass = d.fx.bass;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, update) {
        Widget control(
          String name,
          double value,
          double min,
          double max,
          ValueChanged<double> set,
        ) => Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(name, style: Theme.of(ctx).textTheme.labelLarge),
                ),
                Text(
                  value.toStringAsFixed(2),
                  style: Theme.of(ctx).textTheme.labelLarge?.copyWith(
                    color: Theme.of(ctx).colorScheme.primary,
                  ),
                ),
              ],
            ),
            Slider(
              value: value,
              min: min,
              max: max,
              divisions: 20,
              onChanged: (v) => update(() => set(v)),
            ),
          ],
        );
        return AlertDialog(
          title: const SectionTitle('Clip details', Icons.tune_rounded),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    initialValue: d.name,
                    decoration: const InputDecoration(labelText: 'Clip name'),
                    onChanged: (v) => d.name = v,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    initialValue: d.tags,
                    decoration: const InputDecoration(
                      labelText: 'Tags, comma separated',
                    ),
                    onChanged: (v) => d.tags = v,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    initialValue: d.lists,
                    decoration: const InputDecoration(
                      labelText: 'Clip playlists, comma separated',
                    ),
                    onChanged: (v) => d.lists = v,
                  ),
                  const SizedBox(height: 20),
                  const SectionTitle(
                    'Mix effects',
                    Icons.graphic_eq_rounded,
                    alternate: true,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Applied to mixes and WAV exports.',
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 16),
                  control('Speed & pitch ×', speed, .5, 1.5, (v) => speed = v),
                  control('Fade in (s)', fadeIn, 0, 5, (v) => fadeIn = v),
                  control('Fade out (s)', fadeOut, 0, 5, (v) => fadeOut = v),
                  control('Reverb', room, 0, .7, (v) => room = v),
                  control('Bass', bass, -1, 1, (v) => bass = v),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save'),
            ),
          ],
        );
      },
    ),
  );
  if (ok != true) return;
  d.fx = (
    speed: speed,
    fadeIn: fadeIn,
    fadeOut: fadeOut,
    room: room,
    bass: bass,
  );
  final saved = await d.save(prefs);
  _clipRevision.value++;
  if (!saved && context.mounted) {
    _notice(context, 'Could not save clip details');
  }
}

Future<void> _mix(
  BuildContext context,
  SharedPreferences prefs,
  List<_Entry> entries,
) async {
  final preview = context.read<StudioPreview>();
  final parts = [for (final (_, c) in entries) (c, _Details(prefs, c).fx)];
  double overlap = parts.length > 1 ? 1 : 0;
  Directory? temp;
  bool busy = false;
  String? error;
  try {
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) {
          Future<void> run(bool export) async {
            update(() {
              busy = true;
              error = null;
            });
            try {
              await preview.reset();
              final bytes = await renderClips(parts, overlap);
              if (!ctx.mounted) return;
              if (export) {
                await FilePicker.saveFile(
                  fileName: 'Tunomize.wav',
                  mimeType: 'audio/wav',
                  bytes: bytes,
                );
              } else {
                temp ??= await Directory.systemTemp.createTemp('tunomize-mix-');
                final file = File('${temp!.path}/mix.wav');
                await file.writeAsBytes(bytes);
                if (ctx.mounted) preview.play(file.path, 0);
              }
            } catch (e) {
              error = e is FormatException
                  ? e.message
                  : 'Cannot process this audio. Try a shorter MP3, WAV or Ogg file.';
            } finally {
              if (ctx.mounted) update(() => busy = false);
            }
          }

          return PopScope(
            canPop: !busy,
            child: AlertDialog(
              title: DialogHeading(
                SectionTitle(
                  parts.length > 1
                      ? 'Medley · ${parts.length} clips'
                      : 'Clip mix',
                  Icons.multitrack_audio_rounded,
                ),
                enabled: !busy,
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Uses saved effects. Up to 5 minutes of output.',
                    ),
                    const SizedBox(height: 12),
                    if (parts.length > 1) ...[
                      Text('Crossfade ${overlap.toStringAsFixed(1)} s'),
                      Slider(
                        value: overlap,
                        max: 5,
                        divisions: 10,
                        onChanged: busy
                            ? null
                            : (v) => update(() => overlap = v),
                      ),
                    ],
                    if (busy) const LinearProgressIndicator(),
                    if (error != null) Text(error!),
                    ListenableBuilder(
                      listenable: preview,
                      builder: (_, _) => Column(
                        children: [
                          if (preview.error != null) Text(preview.error!),
                          FilledButton.tonalIcon(
                            icon: Icon(
                              preview.active
                                  ? Icons.stop_rounded
                                  : Icons.play_arrow_rounded,
                            ),
                            onPressed: busy
                                ? null
                                : preview.active
                                ? preview.pause
                                : () => run(false),
                            label: Text(preview.active ? 'Stop' : 'Play mix'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                FilledButton(
                  onPressed: busy ? null : () => run(true),
                  child: const Text('Export WAV'),
                ),
              ],
            ),
          );
        },
      ),
    );
  } finally {
    await preview.reset();
    if (temp != null) await temp!.delete(recursive: true);
  }
}
