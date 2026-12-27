import 'package:tunomize/ui/core/library_panel.dart';
import 'package:tunomize/ui/core/library_page.dart';
import 'package:tunomize/ui/core/overflow_label.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/data/services/batch_tags.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';

class BatchEditor extends StatefulWidget {
  const BatchEditor({super.key, this.paths});
  final Set<String>? paths;
  @override
  State<BatchEditor> createState() => _BatchEditorState();
}

class _BatchEditorState extends State<BatchEditor> {
  final selected = <String>{};
  String search = '';
  int done = 0, total = 0;

  Future<void> edit(List<Track> tracks, {bool tagsOnly = false}) async {
    final library = context.read<CollectionViewModel>();
    final changes = await showDialog<TagChanges>(
      context: context,
      builder: (_) => tagsOnly ? const _AddTags() : const _Fields(),
    );
    if (changes == null || !mounted) return;
    final targets = tracks
        .where((song) => changes.describe(song).isNotEmpty)
        .toList();
    if (targets.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('These songs already match your changes.'),
        ),
      );
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(
          changes.libraryOnly
              ? 'Update ${targets.length} songs?'
              : 'Update ${targets.length} MP3 files?',
        ),
        content: SizedBox(
          width: 460,
          height: 340,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                changes.libraryOnly
                    ? 'Tags are saved in this library only.'
                    : 'Only the listed MP3 fields will change. Library tags stay unchanged.',
              ),
              const Divider(),
              Expanded(
                child: ListView.builder(
                  itemCount: targets.length,
                  itemBuilder: (_, i) {
                    final song = targets[i];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(song.title),
                      subtitle: Text(
                        [song.path, ...changes.describe(song)].join('\n'),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Apply changes'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      done = 0;
      search = '';
      total = targets.length;
    });
    try {
      final failed = await library.batchEdit(targets, changes, (n) {
        if (mounted) setState(() => done = n);
      });
      if (!mounted) return;
      selected
        ..clear()
        ..addAll(failed.keys);
      final message =
          'Updated ${targets.length - failed.length} of ${targets.length} songs.';
      if (failed.isEmpty) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(message)));
      } else {
        await showDialog<void>(
          context: context,
          builder: (c) => AlertDialog(
            title: Text(message),
            content: SizedBox(
              width: 420,
              height: 280,
              child: ListView(
                children: [
                  const Text('Review these files before retrying.'),
                  for (final entry in failed.entries)
                    ListTile(
                      title: Text(entry.key),
                      subtitle: Text(entry.value),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('Done'),
              ),
            ],
          ),
        );
      }
    } finally {
      if (mounted) setState(() => total = 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tracks = context.watch<CollectionViewModel>().tracks.where(
      (t) => widget.paths?.contains(t.path) ?? true,
    );
    final visible = tracks
        .where(
          (song) => [
            song.title,
            song.artist,
            song.album ?? '',
            ...song.tags,
            ...song.genres ?? <String>[],
          ].any((v) => v.toLowerCase().contains(search)),
        )
        .toList();
    final picked = tracks
        .where((song) => selected.contains(song.path))
        .toList();
    final all =
        visible.isNotEmpty && visible.every((t) => selected.contains(t.path));
    return PopScope(
      canPop: total == 0,
      child: LibraryPage(
        icon: Icons.edit_note_rounded,
        title: 'Batch editor',
        automaticallyImplyLeading: total == 0,
        body: SafeArea(
          child: total > 0
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Updating $done of $total'),
                      LinearProgressIndicator(value: done / total),
                    ],
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.all(12),
                  child: LibraryPanel(
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                          child: TextField(
                            decoration: const InputDecoration(
                              prefixIcon: Icon(Icons.search),
                              hintText: 'Song, artist, album, genre or tag',
                            ),
                            onChanged: (value) => setState(
                              () => search = value.trim().toLowerCase(),
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            TextButton(
                              onPressed: visible.isEmpty
                                  ? null
                                  : () => setState(() {
                                      final paths = visible.map(
                                        (song) => song.path,
                                      );
                                      if (all) {
                                        selected.removeAll(paths);
                                      } else {
                                        selected.addAll(paths);
                                      }
                                    }),
                              child: Text(
                                all ? 'Deselect matches' : 'Select matches',
                              ),
                            ),
                            const Spacer(),
                            TextButton(
                              onPressed: picked.isEmpty
                                  ? null
                                  : () => setState(selected.clear),
                              child: const Text('Clear all'),
                            ),
                          ],
                        ),
                        Expanded(
                          child: visible.isEmpty
                              ? const Center(child: Text('No matching songs'))
                              : ListView.builder(
                                  itemCount: visible.length,
                                  itemBuilder: (_, i) {
                                    final song = visible[i];
                                    return CheckboxListTile(
                                      selected: selected.contains(song.path),
                                      value: selected.contains(song.path),
                                      title: Text(song.title),
                                      subtitle: OverflowLabel(
                                        [
                                          song.artist,
                                          if (song.album != null) song.album!,
                                          song.path,
                                        ].join(' · '),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      onChanged: (value) => setState(() {
                                        if (value == true) {
                                          selected.add(song.path);
                                        } else {
                                          selected.remove(song.path);
                                        }
                                      }),
                                    );
                                  },
                                ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(12),
                          child: Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              OutlinedButton.icon(
                                icon: const Icon(Icons.label_outline),
                                label: const Text('Add tags'),
                                onPressed: picked.isEmpty
                                    ? null
                                    : () => edit(picked, tagsOnly: true),
                              ),
                              FilledButton.icon(
                                icon: const Icon(Icons.edit),
                                onPressed: picked.isEmpty
                                    ? null
                                    : () => edit(picked),
                                label: Text('Edit selected (${picked.length})'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

class _Fields extends StatefulWidget {
  const _Fields();
  @override
  State<_Fields> createState() => _FieldsState();
}

class _FieldsState extends State<_Fields> {
  String artist = '', album = '', year = '', genres = '';
  @override
  Widget build(BuildContext context) {
    final genreList = genres
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList();
    final invalid = year.isNotEmpty && (int.tryParse(year) ?? 0) < 1;
    final empty =
        artist.isEmpty && album.isEmpty && year.isEmpty && genreList.isEmpty;
    return AlertDialog(
      title: const Text('Edit MP3 metadata'),
      scrollable: true,
      content: SizedBox(
        width: 380,
        child: Column(
          spacing: 16,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Blank fields stay unchanged. Entering genres replaces the genre list.',
            ),
            TextField(
              decoration: const InputDecoration(labelText: 'Artist'),
              onChanged: (s) => setState(() => artist = s.trim()),
            ),
            TextField(
              decoration: const InputDecoration(labelText: 'Album'),
              onChanged: (s) => setState(() => album = s.trim()),
            ),
            TextField(
              decoration: InputDecoration(
                labelText: 'Year',
                errorText: invalid ? 'Enter a positive year' : null,
              ),
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(4),
              ],
              onChanged: (s) => setState(() => year = s),
            ),
            TextField(
              decoration: const InputDecoration(
                labelText: 'Genres',
                hintText: 'Jazz, Soul',
              ),
              onChanged: (s) => setState(() => genres = s),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: empty || invalid
              ? null
              : () => Navigator.pop(
                  context,
                  TagChanges(
                    artist: artist.isEmpty ? null : artist,
                    album: album.isEmpty ? null : album,
                    year: int.tryParse(year),

                    genres: genreList.isEmpty ? null : genreList,
                  ),
                ),
          child: const Text('Review changes'),
        ),
      ],
    );
  }
}

class _AddTags extends StatefulWidget {
  const _AddTags();
  @override
  State<_AddTags> createState() => _AddTagsState();
}

class _AddTagsState extends State<_AddTags> {
  String labels = '';
  @override
  Widget build(BuildContext context) {
    final additions = Track.parseTags(labels);
    return AlertDialog(
      title: const Text('Add library tags'),
      scrollable: true,
      content: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: TextField(
          decoration: const InputDecoration(
            labelText: 'Add tags',
            hintText: 'Workout, Road trip',
            helperText: 'Keeps existing tags. Library only',
          ),
          onChanged: (s) => setState(() => labels = s),
        ),
      ),

      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: additions.isEmpty
              ? null
              : () => Navigator.pop(context, TagChanges(tags: additions)),
          child: const Text('Review changes'),
        ),
      ],
    );
  }
}
