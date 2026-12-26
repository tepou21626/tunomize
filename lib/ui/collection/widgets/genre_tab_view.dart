import 'package:tunomize/ui/core/overflow_label.dart';
import 'package:tunomize/ui/core/library_panel.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'track_list_view.dart';

enum _Kind {
  genre,
  tag;

  List<String> labelsFor(Track track) =>
      this == _Kind.tag ? track.tags : track.genres ?? const [];
}

typedef _Choice = (_Kind, String);

class GenreTabView extends StatefulWidget {
  const GenreTabView({super.key, this.initialGenre});

  final String? initialGenre;

  @override
  State<GenreTabView> createState() => _GenreTabViewState();
}

class _GenreTabViewState extends State<GenreTabView>
    with AutomaticKeepAliveClientMixin {
  late final _selected = <_Choice>{
    if (widget.initialGenre case final name?)
      (_Kind.genre, name.trim().toLowerCase()),
  };
  final _collapsed = <_Kind>{};
  bool _all = false;
  String _query = '';
  Future<void> _delete(
    CollectionViewModel library,
    _Kind kind,
    String name,
  ) async {
    final count = library.tracks
        .where(
          (track) => kind
              .labelsFor(track)
              .any((tag) => tag.trim().toLowerCase() == name.toLowerCase()),
        )
        .length;
    var saving = false;
    var reason = "Check file access and rescan your library.";
    final failures = await showDialog<int>(
      context: context,
      barrierDismissible: false,
      builder: (dialog) => StatefulBuilder(
        builder: (context, update) => PopScope(
          canPop: !saving,
          child: AlertDialog(
            title: Text('Delete ${kind.name} "$name"?'),
            content: saving
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Removing ${kind.name}...'),
                      SizedBox(height: 16),
                      LinearProgressIndicator(),
                    ],
                  )
                : Text(
                    kind == _Kind.tag
                        ? 'Remove this tag from $count ${count == 1 ? "song" : "songs"}? Genres, other tags and audio files will stay unchanged.'
                        : 'Remove this genre from $count ${count == 1 ? "song" : "songs"} and update the MP3 tags? All songs, library tags and other genres will be kept.',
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
                          if (kind == _Kind.tag) {
                            result = await library.deleteTag(name);
                          } else {
                            final errors = await library.deleteGenre(name);
                            result = errors.length;
                            reason = errors.toSet().join(" ");
                          }
                        } catch (_) {
                          result = -1;
                        }
                        if (dialog.mounted) Navigator.pop(dialog, result);
                      },
                      child: Text('Delete ${kind.name}'),
                    ),
                  ],
          ),
        ),
      ),
    );
    if (!mounted || failures == null) return;
    final message = switch (failures) {
      0 => 'Removed ${kind.name} "$name" from all songs.',
      -1 =>
        'Could not finish updating "$name". Rescan your library and try again.',
      _ =>
        'Could not update $failures ${failures == 1 ? "song" : "songs"}. $reason',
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
    final names = <_Choice, String>{};
    for (final track in tracks) {
      for (final kind in _Kind.values) {
        for (final raw in kind.labelsFor(track)) {
          final name = raw.trim();
          if (name.isNotEmpty) {
            names.putIfAbsent((kind, name.toLowerCase()), () => name);
          }
        }
      }
    }
    _selected.retainAll(names.keys);
    final matches = _selected.isEmpty
        ? <Track>[]
        : tracks.where((track) {
            bool has(_Choice choice) => choice.$1
                .labelsFor(track)
                .any((s) => s.trim().toLowerCase() == choice.$2);
            return _all ? _selected.every(has) : _selected.any(has);
          }).toList();

    final colors = Theme.of(context).colorScheme;
    Iterable<Widget> section(_Kind kind) sync* {
      final visible =
          names.keys
              .where((key) => key.$1 == kind && key.$2.contains(_query))
              .toList()
            ..sort((a, b) => a.$2.compareTo(b.$2));
      final title = kind == _Kind.genre ? 'Genres' : 'Tags';
      final collapsed = _collapsed.contains(kind);
      yield SliverToBoxAdapter(
        child: InkWell(
          mouseCursor: WidgetStateMouseCursor.clickable,
          onTap: () => setState(() {
            if (collapsed) {
              _collapsed.remove(kind);
            } else {
              _collapsed.add(kind);
            }
          }),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Row(
              children: [
                Icon(
                  kind == _Kind.genre
                      ? Icons.category_rounded
                      : Icons.label_rounded,
                  size: 18,
                  color: colors.primary,
                ),
                const SizedBox(width: 8),
                Text(title, style: Theme.of(context).textTheme.titleSmall),
                const Spacer(),
                Text(
                  '${visible.length}',
                  style: Theme.of(context).textTheme.labelMedium,
                ),
                Icon(collapsed ? Icons.expand_more : Icons.expand_less),
              ],
            ),
          ),
        ),
      );
      if (collapsed) return;
      if (visible.isEmpty) {
        yield SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: Text(
              _query.isEmpty
                  ? 'No ${kind.name}s in your library'
                  : 'No ${kind.name}s found',
            ),
          ),
        );
      } else {
        yield SliverList.builder(
          itemCount: visible.length,
          itemBuilder: (context, index) {
            final key = visible[index];
            final checked = _selected.contains(key);
            return CheckboxListTile(
              dense: true,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(names[key]!),
              secondary: IconButton(
                tooltip: 'Delete ${kind.name} ${names[key]}',
                icon: const Icon(Icons.delete_outline_rounded, size: 20),
                onPressed: () => _delete(library, kind, names[key]!),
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
        );
      }
    }

    final picker = Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
          child: TextField(
            controller: _search,
            onChanged: (text) => setState(() {
              _query = text.trim().toLowerCase();
              _collapsed.clear();
            }),
            decoration: InputDecoration(
              hintText: 'Search genres and tags',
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
          child: CustomScrollView(
            primary: false,
            slivers: [for (final kind in _Kind.values) ...section(kind)],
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
                segments: [
                  ButtonSegment(
                    value: false,
                    label: Text('OR'),
                    tooltip: 'Match any selected genre or tag',
                  ),
                  ButtonSegment(
                    value: true,
                    label: Text('AND'),
                    tooltip: 'Match every selected genre or tag',
                  ),
                ],
                selected: {_all},
                onSelectionChanged: (values) =>
                    setState(() => _all = values.single),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OverflowLabel(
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
                        ? 'Select genres or tags to see songs'
                        : 'No songs match these filters',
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
                  height: (size.maxHeight * .48).clamp(64.0, 310.0),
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
