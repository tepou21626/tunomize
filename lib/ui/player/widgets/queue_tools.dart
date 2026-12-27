import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tunomize/data/repositories/playback_repository.dart';
import 'package:tunomize/data/repositories/tracks_repository.dart';
import 'package:tunomize/domain/models/track.dart';

({List<Track> tracks, int missing}) matchQueue(
  Iterable<String> paths,
  List<Track> songs, {
  bool portable = false,
}) {
  final exact = {for (final t in songs) t.path: t};
  String name(String s) => s.split(RegExp(r'[/\\]')).last.toLowerCase();
  final names = <String, Track?>{};
  if (portable) {
    for (final song in songs) {
      final key = name(song.path);
      names[key] = names.containsKey(key) ? null : song;
    }
  }
  final tracks = <Track>[];
  var missing = 0;
  for (final path in paths) {
    final t = exact[path] ?? names[name(path)];
    if (t == null) {
      missing++;
    } else {
      tracks.add(t);
    }
  }
  return (tracks: tracks, missing: missing);
}

Future<void> openQueueTools(BuildContext context, PlaybackRepository player) =>
    showDialog<void>(context: context, builder: (_) => _Tools(player));

class _Tools extends StatefulWidget {
  const _Tools(this.player);
  final PlaybackRepository player;
  @override
  State<_Tools> createState() => _ToolsState();
}

class _ToolsState extends State<_Tools> {
  final prefs = SharedPreferencesAsync();
  static const key = 'savedQueues.v1';
  final name = TextEditingController();
  Map<String, dynamic> saved = {};
  String? message;
  bool ready = false;
  @override
  void initState() {
    super.initState();
    run(() async {
      saved =
          jsonDecode(await prefs.getString(key) ?? '{}')
              as Map<String, dynamic>;
      ready = true;
    });
  }

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() task) async {
    try {
      await task();
    } catch (_) {
      message = 'Could not complete the queue operation.';
    }
    if (mounted) setState(() {});
  }

  Future<void> persist(Map<String, dynamic> updated) async {
    await prefs.setString(key, jsonEncode(updated));
    saved = updated;
  }

  Future<void> restore(Iterable<String> paths, {bool portable = false}) async {
    if (!mounted) return;
    final result = matchQueue(
      paths,
      context.read<TracksRepository>().tracks,
      portable: portable,
    );
    if (result.tracks.isEmpty) {
      message = 'No matching songs in your library.';
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Replace queue?'),
        content: Text(
          'Play ${result.tracks.length} songs in order. ${result.missing} unavailable or ambiguous entries will be skipped.',
        ),
        actions: [
          TextButton(
            style: const ButtonStyle(
              mouseCursor: WidgetStateMouseCursor.clickable,
            ),
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: const ButtonStyle(
              mouseCursor: WidgetStateMouseCursor.clickable,
            ),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Play'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      Navigator.pop(context);
      await widget.player.setQueue(result.tracks, shuffled: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.player;
    final heading = Theme.of(context).textTheme.titleSmall;
    return AlertDialog(
      title: const Text('Queue tools'),
      scrollable: true,
      content: SizedBox(
        width: 480,
        child: Column(
          spacing: 12,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (message != null) Text(message!),
            if (p.currentTrack.value != null) ...[
              ListenableBuilder(
                listenable: Listenable.merge([
                  p.stopAfter,
                  p.sleepUntil,
                  p.loop,
                  p.activeTrackPosition,
                ]),
                builder: (context, _) {
                  final range = p.loop.value;
                  final pos = p.activeTrackPosition.value;
                  final until = p.sleepUntil.value;
                  return Column(
                    spacing: 8,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Sleep timer', style: heading),
                      if (until != null)
                        Text(
                          'Pause at ${TimeOfDay.fromDateTime(until).format(context)}',
                        ),
                      Wrap(
                        spacing: 10,
                        runSpacing: 6,
                        children: [
                          for (final n in [15, 30, 60])
                            ActionChip(
                              mouseCursor: WidgetStateMouseCursor.clickable,
                              label: Text('$n min'),
                              onPressed: () =>
                                  p.setSleep(after: Duration(minutes: n)),
                            ),
                          for (final end in SleepEnd.values)
                            ChoiceChip(
                              mouseCursor: WidgetStateMouseCursor.clickable,
                              label: Text('After ${end.name}'),
                              selected: p.stopAfter.value == end,
                              onSelected: (v) =>
                                  p.setSleep(end: v ? end : null),
                            ),
                          if (until != null || p.stopAfter.value != null)
                            ActionChip(
                              mouseCursor: WidgetStateMouseCursor.clickable,
                              label: const Text('Cancel timer'),
                              onPressed: () => p.setSleep(),
                            ),
                        ],
                      ),
                      const Divider(height: 16),
                      Text('A–B loop · ${pos.inSeconds}s', style: heading),
                      Wrap(
                        spacing: 10,
                        runSpacing: 6,
                        children: [
                          ActionChip(
                            mouseCursor: WidgetStateMouseCursor.clickable,
                            label: Text(
                              range == null
                                  ? 'Set A'
                                  : 'A · ${range.$1.inSeconds}s',
                            ),
                            onPressed: () {
                              if (p.stopAfter.value != null) p.setSleep();
                              p.loop.value = (pos, null);
                            },
                          ),
                          ActionChip(
                            mouseCursor: WidgetStateMouseCursor.clickable,
                            label: Text(
                              range?.$2 == null
                                  ? 'Set B'
                                  : 'B · ${range!.$2!.inSeconds}s',
                            ),
                            onPressed:
                                range == null ||
                                    pos - range.$1 < const Duration(seconds: 1)
                                ? null
                                : () => p.loop.value = (range.$1, pos),
                          ),
                          if (range != null)
                            ActionChip(
                              mouseCursor: WidgetStateMouseCursor.clickable,
                              label: const Text('Clear loop'),
                              onPressed: () => p.loop.value = null,
                            ),
                        ],
                      ),
                      const Divider(height: 16),
                    ],
                  );
                },
              ),
            ],
            if (ready && p.queue.isNotEmpty)
              TextField(
                controller: name,
                decoration: InputDecoration(
                  labelText: 'Save queue as',
                  suffixIcon: IconButton(
                    mouseCursor: WidgetStateMouseCursor.clickable,
                    tooltip: 'Save queue',
                    icon: const Icon(Icons.save),
                    onPressed: () => run(() async {
                      final label = name.text.trim();
                      if (label.isEmpty || saved.containsKey(label)) {
                        message = 'Enter a new queue name.';
                        return;
                      }
                      await persist({
                        ...saved,
                        label: p.queue.map((t) => t.path).toList(),
                      });
                      message = 'Queue saved.';
                      name.clear();
                    }),
                  ),
                ),
              ),
            for (final entry in saved.entries)
              ListTile(
                mouseCursor: WidgetStateMouseCursor.clickable,
                title: Text(entry.key),
                leading: const Icon(Icons.play_arrow),
                onTap: () =>
                    run(() => restore((entry.value as List).cast<String>())),
                trailing: IconButton(
                  mouseCursor: WidgetStateMouseCursor.clickable,
                  tooltip: 'Remove saved queue',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => run(() async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (c) => AlertDialog(
                        title: Text('Remove ${entry.key}?'),
                        actions: [
                          TextButton(
                            style: const ButtonStyle(
                              mouseCursor: WidgetStateMouseCursor.clickable,
                            ),
                            onPressed: () => Navigator.pop(c),
                            child: const Text('Cancel'),
                          ),
                          TextButton(
                            style: const ButtonStyle(
                              mouseCursor: WidgetStateMouseCursor.clickable,
                            ),
                            onPressed: () => Navigator.pop(c, true),
                            child: const Text('Remove'),
                          ),
                        ],
                      ),
                    );
                    if (ok == true) {
                      await persist({...saved}..remove(entry.key));
                    }
                  }),
                ),
              ),
            Wrap(
              spacing: 12,
              runSpacing: 6,
              children: [
                TextButton(
                  style: const ButtonStyle(
                    mouseCursor: WidgetStateMouseCursor.clickable,
                  ),
                  onPressed: () => run(() async {
                    final file = await FilePicker.pickFile(
                      type: FileType.custom,
                      allowedExtensions: ['m3u', 'm3u8'],
                    );
                    if (file == null) return;
                    final lines = <String>[];
                    var size = 0;
                    await for (final line
                        in file
                            .readAsByteStream()
                            .map<List<int>>((b) => b)
                            .transform(utf8.decoder)
                            .transform(const LineSplitter())) {
                      size += line.length + 1;
                      if (size > 4000000) throw const FormatException();
                      if (line.trim().isNotEmpty &&
                          !line.trim().startsWith('#')) {
                        lines.add(line.trim());
                      }
                    }
                    await restore(lines, portable: true);
                  }),
                  child: const Text('Import M3U'),
                ),
                TextButton(
                  style: const ButtonStyle(
                    mouseCursor: WidgetStateMouseCursor.clickable,
                  ),
                  onPressed: p.queue.isEmpty
                      ? null
                      : () => run(() async {
                          await FilePicker.saveFile(
                            fileName: 'Tunomize.m3u8',
                            mimeType: 'audio/x-mpegurl',
                            bytes: utf8.encode(
                              [
                                '#EXTM3U',
                                for (final t in p.queue) t.path,
                              ].join('\n'),
                            ),
                          );
                        }),
                  child: const Text('Export M3U8'),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          style: const ButtonStyle(
            mouseCursor: WidgetStateMouseCursor.clickable,
          ),
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
      ],
    );
  }
}
