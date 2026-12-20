import 'package:tunomize/ui/core/library_panel.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'track_list_view.dart';

class GenreTabView extends StatefulWidget {
  const GenreTabView({super.key, this.initialGenre});
  final String? initialGenre;

  @override
  State<GenreTabView> createState() => _GenreTabViewState();
}

class _GenreTabViewState extends State<GenreTabView>
    with AutomaticKeepAliveClientMixin {
  late final _selected = <String>{
    if (widget.initialGenre case final name?) name.trim().toLowerCase(),
  };
  bool _all = false;
  String _query = '';
  Future<void> _delete(CollectionViewModel library, String name) async {
    final count = library.tracks
        .where(
          (track) =>
              track.genres?.any(
                (tag) => tag.trim().toLowerCase() == name.toLowerCase(),
              ) ??
              false,
        )
        .length;
    var saving = false;
    final failures = await showDialog<int>(
      context: context,
      barrierDismissible: false,
      builder: (dialog) => StatefulBuilder(
        builder: (context, update) => PopScope(
          canPop: !saving,
          child: AlertDialog(
            title: Text('Delete "$name"?'),
            content: saving
                ? const Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Updating song tags...'),
                      SizedBox(height: 16),
                      LinearProgressIndicator(),
                    ],
                  )
                : Text(
                    'Remove this genre from $count ${count == 1 ? "song" : "songs"} and update the MP3 tags? All songs and other genres will be kept.',
                  ),
            actions: saving
                ? []
                : [
                    TextButton(
                      onPressed: () => Navigator.pop(dialog),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: Theme.of(context).colorScheme.error,
                        foregroundColor: Theme.of(context).colorScheme.onError,
                      ),
                      onPressed: () async {
                        if (saving) return;
                        update(() => saving = true);
                        int result;
                        try {
                          result = await library.deleteGenre(name);
                        } catch (_) {
                          result = -1;
                        }
                        if (dialog.mounted) Navigator.pop(dialog, result);
                      },
                      child: const Text('Delete genre'),
                    ),
                  ],
          ),
        ),
      ),
    );
    if (!mounted || failures == null) return;
    final message = switch (failures) {
      0 => 'Removed "$name" from all songs.',
      -1 =>
        'Could not finish updating "$name". Rescan your library and try again.',
      _ =>
        'Could not update $failures ${failures == 1 ? "song" : "songs"}. Check file access and rescan your library.',
    };
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  final _search = TextEditingController();

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final library = context.watch<CollectionViewModel>();
    final tracks = library.tracks;
    final names = <String, String>{};
    for (final track in tracks) {
      for (final genre in track.genres ?? const <String>[]) {
        final name = genre.trim();
        if (name.isNotEmpty) names.putIfAbsent(name.toLowerCase(), () => name);
      }
    }
    _selected.retainAll(names.keys);
    final visible = names.keys.where((key) => key.contains(_query)).toList()
      ..sort();
    final matches = _selected.isEmpty
        ? <Track>[]
        : tracks.where((track) {
            final tags = track.genres;
            if (tags == null) return false;
            final keys = tags.map((tag) => tag.trim().toLowerCase());
            return _all
                ? _selected.every(keys.contains)
                : keys.any(_selected.contains);
          }).toList();

    final colors = Theme.of(context).colorScheme;
    final picker = Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
          child: TextField(
            controller: _search,
            onChanged: (text) =>
                setState(() => _query = text.trim().toLowerCase()),
            decoration: InputDecoration(
              hintText: 'Search genres',
              isDense: true,
              filled: true,
              fillColor: colors.surfaceContainerHighest.withValues(alpha: .55),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: colors.primary, width: 2),
              ),
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: () => setState(() {
                        _search.clear();
                        _query = '';
                      }),
                      icon: const Icon(Icons.close_rounded),
                    ),
            ),
          ),
        ),
        Expanded(
          child: visible.isEmpty
              ? Center(
                  child: Text(
                    names.isEmpty
                        ? 'No genres in your library'
                        : 'No genres found',
                  ),
                )
              : ListView.builder(
                  primary: false,
                  itemCount: visible.length,
                  itemBuilder: (context, index) {
                    final key = visible[index];
                    final checked = _selected.contains(key);
                    return CheckboxListTile(
                      dense: true,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(names[key]!),
                      secondary: IconButton(
                        tooltip: 'Delete ${names[key]}',
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          size: 20,
                        ),
                        onPressed: () => _delete(library, names[key]!),
                      ),
                      selected: checked,
                      value: checked,
                      onChanged: (value) => setState(() {
                        if (value == true) {
                          _selected.add(key);
                        } else {
                          _selected.remove(key);
                        }
                      }),
                    );
                  },
                ),
        ),
      ],
    );
    final results = Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: false,
                    label: Text('OR'),
                    tooltip: 'Match any selected genre',
                  ),
                  ButtonSegment(
                    value: true,
                    label: Text('AND'),
                    tooltip: 'Match every selected genre',
                  ),
                ],
                selected: {_all},
                onSelectionChanged: (values) =>
                    setState(() => _all = values.single),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '${matches.length} ${matches.length == 1 ? "song" : "songs"}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (_selected.isNotEmpty)
                TextButton(
                  onPressed: () => setState(_selected.clear),
                  child: Text('Clear (${_selected.length})'),
                ),
            ],
          ),
        ),
        Expanded(
          child: matches.isEmpty
              ? Center(
                  child: Text(
                    _selected.isEmpty
                        ? 'Select genres to see songs'
                        : 'No songs match these genres',
                  ),
                )
              : TrackListView(source: matches),
        ),
      ],
    );
    final genresCard = LibraryPanel(child: picker);
    final songsCard = LibraryPanel(child: results);
    return Padding(
      padding: const EdgeInsets.all(12),
      child: LayoutBuilder(
        builder: (context, size) {
          if (size.maxWidth < 620) {
            return Column(
              spacing: 12,
              children: [
                SizedBox(
                  height: (size.maxHeight * .42).clamp(64.0, 240.0),
                  child: genresCard,
                ),
                Expanded(child: songsCard),
              ],
            );
          }
          return Row(
            spacing: 12,
            children: [
              SizedBox(
                width: (size.maxWidth * .3).clamp(230.0, 340.0),
                child: genresCard,
              ),
              Expanded(child: songsCard),
            ],
          );
        },
      ),
    );
  }
}
