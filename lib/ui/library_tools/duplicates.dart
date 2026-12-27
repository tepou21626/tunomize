import 'package:tunomize/ui/core/section_title.dart';
import 'package:tunomize/ui/core/library_panel.dart';
import 'package:tunomize/ui/core/library_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/data/services/library_scan.dart';
import 'package:tunomize/data/services/studio_preview.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'package:tunomize/ui/core/edit_track_dialog_widget.dart';

class Duplicates extends StatefulWidget {
  const Duplicates({super.key});
  @override
  State<Duplicates> createState() => _DuplicatesState();
}

class _DuplicatesState extends State<Duplicates> {
  late Future<Matches> results = findDuplicates(
    context.read<CollectionViewModel>().tracks,
  );
  StudioPreview? audio;
  String? preview;
  bool busy = false;
  final removed = <String>{};

  @override
  void dispose() {
    audio?.reset();
    super.dispose();
  }

  Future<void> remove(Candidate item, List<Candidate> group, bool exact) async {
    if (busy ||
        await confirmFileDeletion(context, item.song) != true ||
        !mounted) {
      return;
    }
    final library = context.read<CollectionViewModel>();
    setState(() => busy = true);
    try {
      await audio?.reset();
      final valid = await stillMatched(item, group, exact);
      if (!mounted) return;
      if (!valid) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Files changed since the scan. Scan again before deleting.',
            ),
          ),
        );
        return;
      }
      if (await library.deleteFile(item.song)) removed.add(item.song.path);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not delete this file. Check permissions and scan again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget row(Candidate item, List<Candidate> group, bool exact) {
    final song = item.song;
    final seconds = song.duration.inSeconds;
    final playing = preview == song.path && audio?.active == true;
    return ListTile(
      title: Text(song.title),
      subtitle: Text(
        [
          song.artist,
          if (song.album != null) song.album!,
          '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, "0")} · ${(item.bytes / 1048576).toStringAsFixed(2)} MB${seconds > 0 ? " · ~${(item.bytes * 8 / seconds / 1000).round()} kbps" : ""}',
          song.path,
          if (preview == song.path && audio?.error != null) audio!.error!,
        ].join('\n'),
      ),
      leading: IconButton(
        tooltip: playing ? 'Pause preview' : 'Preview song',
        icon: Icon(playing ? Icons.pause : Icons.play_arrow),
        onPressed: busy
            ? null
            : () {
                final player = audio ??= context.read<StudioPreview>();
                if (playing) {
                  player.pause();
                } else {
                  if (preview != song.path) player.reset();
                  preview = song.path;
                  player.play(song.path, 0);
                }
              },
      ),
      trailing: IconButton(
        tooltip: 'Delete file',
        icon: const Icon(Icons.delete_outline),
        onPressed: busy ? null : () => remove(item, group, exact),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<StudioPreview>();
    return LibraryPage(
      icon: Icons.content_copy_rounded,
      title: 'Duplicate finder',
      actions: [
        IconButton(
          tooltip: 'Scan again',
          icon: const Icon(Icons.refresh),
          onPressed: busy
              ? null
              : () {
                  audio?.reset();
                  setState(() {
                    removed.clear();
                    results = findDuplicates(
                      context.read<CollectionViewModel>().tracks,
                    );
                  });
                },
        ),
      ],
      body: FutureBuilder(
        future: results,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: Text('Scan failed. Tap refresh to retry.'),
            );
          }
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Comparing files…'),
                ],
              ),
            );
          }
          final data = snapshot.requireData;
          final groups =
              [
                for (final exact in [true, false])
                  for (final group in exact ? data.exact : data.similar)
                    (
                      exact,
                      group
                          .where((c) => !removed.contains(c.song.path))
                          .toList(),
                    ),
              ]..removeWhere(
                (g) =>
                    g.$2.length < 2 ||
                    (!g.$1 &&
                        g.$2.first.hash != null &&
                        g.$2.every((c) => c.hash == g.$2.first.hash)),
              );
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: groups.length + 1,
            itemBuilder: (context, i) {
              if (i == 0) {
                return Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SectionTitle(
                        groups.isEmpty
                            ? 'No duplicates found'
                            : '${groups.length} groups to review',
                        groups.isEmpty
                            ? Icons.check_circle_outline
                            : Icons.compare_arrows_rounded,
                      ),
                      if (groups.isNotEmpty)
                        const Text(
                          'Identical files have the same contents. Title and artist matches may be different recordings. Preview before deleting.',
                        ),
                      if (data.skipped > 0)
                        Text(
                          '${data.skipped} empty or inaccessible files skipped.',
                        ),
                      if (busy) const LinearProgressIndicator(),
                    ],
                  ),
                );
              }
              final (exact, items) = groups[i - 1];
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: LibraryPanel(
                  child: ExpansionTile(
                    key: PageStorageKey((exact, items.first.song.path)),
                    title: Text(items.first.song.title),
                    subtitle: Text(
                      '${exact ? "Identical files" : "Same title and artist"} · ${items.length} files',
                    ),
                    leading: Icon(exact ? Icons.copy_all : Icons.music_note),
                    children: [
                      for (final item in items) row(item, items, exact),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
