import 'package:tunomize/ui/core/current_track_highlight.dart';
import 'package:tunomize/ui/playlists/playlist_view_model.dart';
import 'package:tunomize/data/services/options.dart';
import 'package:tunomize/ui/core/hover_text.dart';
import 'package:tunomize/ui/core/desktop_hover.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'package:tunomize/ui/core/track_artwork_widget.dart';

enum _TrackSearchField { title, artist, album, genre, year }

extension on _TrackSearchField {
  String get label => switch (this) {
    _TrackSearchField.title => 'Song',
    _TrackSearchField.artist => 'Artist',
    _TrackSearchField.album => 'Album',
    _TrackSearchField.genre => 'Genres & Tags',
    _TrackSearchField.year => 'Year',
  };
}

class TrackSearchDialog extends StatefulWidget {
  const TrackSearchDialog({
    super.key,
    this.excludedPaths = const {},
    this.selectOnly = false,
    this.playOnSelect = false,
    this.openCollection,
    this.openPlaylist,
  });
  final bool selectOnly, playOnSelect;
  final void Function(int, String)? openCollection;
  final ValueChanged<int>? openPlaylist;

  final Set<String> excludedPaths;

  @override
  State<TrackSearchDialog> createState() => _TrackSearchDialogState();
}

class _TrackSearchDialogState extends State<TrackSearchDialog> {
  static final recent = <String>[];
  bool favorites = false;
  String? format;
  String extension(Track track) => track.path.split('.').last.toUpperCase();
  final TextEditingController _queryController = TextEditingController();
  final Set<_TrackSearchField> _selectedFields = {
    _TrackSearchField.title,
    _TrackSearchField.artist,
    _TrackSearchField.album,
  };

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  bool _matches(Track track, String query) {
    if (query.isEmpty) return true;
    final values = <_TrackSearchField, Iterable<String>>{
      _TrackSearchField.title: [track.title],
      _TrackSearchField.artist: [track.artist],
      _TrackSearchField.album: [track.album ?? ''],
      _TrackSearchField.genre: (track.genres ?? const <String>[]).followedBy(
        track.tags,
      ),
      _TrackSearchField.year: [track.year?.year.toString() ?? ''],
    };
    return _selectedFields.any(
      (field) =>
          values[field]!.any((value) => value.toLowerCase().contains(query)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final collection = context.watch<CollectionViewModel>();
    final query = _queryController.text.trim().toLowerCase();
    final playlists = context.watch<PlaylistViewModel?>();
    final formats =
        collection.tracks
            .map(extension)
            .where((f) => f.length <= 5)
            .toSet()
            .toList()
          ..sort();
    final suggestions =
        collection.tracks
            .where(
              (track) =>
                  !widget.excludedPaths.contains(track.path) &&
                  (!favorites || playlists?.isLiked(track) == true) &&
                  (format == null || extension(track) == format) &&
                  _matches(track, query),
            )
            .toList()
          ..sort((a, b) {
            final aStarts = a.title.toLowerCase().startsWith(query);
            final bStarts = b.title.toLowerCase().startsWith(query);
            if (aStarts != bStarts) return aStarts ? -1 : 1;
            return sortKey(a.title).compareTo(sortKey(b.title));
          });
    void remember() {
      if (query.isEmpty || Option.private.enabled) return;
      recent
        ..remove(query)
        ..insert(0, query);
      if (recent.length > 6) recent.removeLast();
    }

    void select(Track track) {
      remember();
      Navigator.pop(context, track);
    }

    final groups = <String, List<(String, VoidCallback)>>{};
    if (widget.playOnSelect &&
        query.isNotEmpty &&
        !favorites &&
        format == null) {
      bool matches(String name) => name.toLowerCase().contains(query);
      if (widget.openCollection != null) {
        if (_selectedFields.contains(_TrackSearchField.artist)) {
          groups['Artists'] = [
            for (final name in collection.artistNames.where(matches))
              (name, () => widget.openCollection!(1, name)),
          ];
        }
        if (_selectedFields.contains(_TrackSearchField.album)) {
          groups['Albums'] = [
            for (final name in collection.albumNames.where(matches))
              (name, () => widget.openCollection!(2, name)),
          ];
        }
      }
      if (widget.openPlaylist != null && playlists != null) {
        groups['Playlists'] = [
          for (final list in playlists.playlists)
            if (matches(list.name))
              (list.name, () => widget.openPlaylist!(list.id)),
        ];
      }
      groups.removeWhere((_, items) => items.isEmpty);
    }
    Widget matchText(String text) {
      final start = text.toLowerCase().indexOf(query);
      final end = start + query.length;
      if (query.isEmpty ||
          start < 0 ||
          end > text.length ||
          text.substring(start, end).toLowerCase() != query) {
        return HoverText(text, maxLines: 1, overflow: TextOverflow.ellipsis);
      }
      return Text.rich(
        TextSpan(
          children: [
            TextSpan(text: text.substring(0, start)),
            TextSpan(
              text: text.substring(start, end),
              style: TextStyle(
                color: colors.onPrimaryContainer,
                backgroundColor: colors.primaryContainer,
                fontWeight: FontWeight.bold,
              ),
            ),
            TextSpan(text: text.substring(end)),
          ],
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: 560,
        height: MediaQuery.sizeOf(context).height * .78,
        child: CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            widget.playOnSelect
                                ? 'Play a song'
                                : widget.selectOnly
                                ? 'Select a song'
                                : 'Add a song',
                            style: theme.textTheme.headlineSmall,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Cancel',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _queryController,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) {
                        if (query.isNotEmpty && suggestions.isNotEmpty) {
                          select(suggestions.first);
                        }
                      },
                      autofocus: true,
                      decoration: InputDecoration(
                        hintText: 'Search your library',
                        filled: true,
                        fillColor: colors.surfaceContainerHighest,
                        border: const OutlineInputBorder(
                          borderRadius: BorderRadius.all(Radius.circular(28)),
                          borderSide: BorderSide.none,
                        ),
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _queryController.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Clear search',
                                onPressed: () =>
                                    setState(_queryController.clear),
                                icon: const Icon(Icons.clear_rounded),
                              ),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                    if (query.isEmpty &&
                        !Option.private.enabled &&
                        recent.isNotEmpty)
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          spacing: 6,
                          children: [
                            for (final term in recent)
                              InputChip(
                                mouseCursor: WidgetStateMouseCursor.clickable,
                                avatar: const Icon(Icons.history, size: 16),
                                label: Text(term),
                                onDeleted: () =>
                                    setState(() => recent.remove(term)),
                                onPressed: () => setState(
                                  () => _queryController.text = term,
                                ),
                              ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 14),
                    Text(
                      'Search in',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final field in _TrackSearchField.values)
                          FilterChip(
                            mouseCursor: windowsClickCursor,
                            label: Text(field.label),
                            selected: _selectedFields.contains(field),
                            onSelected: (selected) => setState(() {
                              if (selected) {
                                _selectedFields.add(field);
                              } else if (_selectedFields.length > 1) {
                                _selectedFields.remove(field);
                              }
                            }),
                          ),
                      ],
                    ),
                    if (playlists != null || formats.isNotEmpty)
                      const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        if (playlists != null)
                          FilterChip(
                            mouseCursor: WidgetStateMouseCursor.clickable,
                            label: const Text('Favorites'),
                            selected: favorites,
                            onSelected: (v) => setState(() => favorites = v),
                          ),
                        for (final f in formats)
                          FilterChip(
                            mouseCursor: WidgetStateMouseCursor.clickable,
                            label: Text(f),
                            selected: format == f,
                            onSelected: (v) =>
                                setState(() => format = v ? f : null),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            for (final group in groups.entries)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          group.key,
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                      SizedBox(
                        height: 40 + MediaQuery.textScalerOf(context).scale(16),
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: group.value.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 8),
                          itemBuilder: (_, i) {
                            final (name, open) = group.value[i];
                            return Center(
                              child: ActionChip(
                                label: matchText(name),
                                onPressed: () {
                                  remember();
                                  Navigator.pop(context);
                                  open();
                                },
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (groups.isNotEmpty && suggestions.isNotEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text('Songs', style: theme.textTheme.titleSmall),
                ),
              ),
            if (suggestions.isEmpty && groups.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: collection.isInitialized
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text('No matching songs found.'),
                            TextButton(
                              onPressed: () => setState(() {
                                _queryController.clear();
                                favorites = false;
                                format = null;
                                _selectedFields
                                  ..clear()
                                  ..addAll([
                                    _TrackSearchField.title,
                                    _TrackSearchField.artist,
                                    _TrackSearchField.album,
                                  ]);
                              }),
                              child: const Text('Clear filters'),
                            ),
                          ],
                        )
                      : const Text('Loading your music library...'),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                sliver: SliverList.builder(
                  itemCount: suggestions.length,
                  itemBuilder: (context, index) {
                    final track = suggestions[index];
                    final details = [
                      track.artist,
                      if (track.album?.trim().isNotEmpty == true) track.album!,
                      if (track.year != null) track.year!.year.toString(),
                    ].join(' · ');
                    return DesktopHover.item(
                      child: Card(
                        color: colors.surface,
                        clipBehavior: Clip.antiAlias,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: CurrentTrackHighlight(
                          track: track,
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10,
                            ),
                            leading: TrackArtworkWidget(
                              key: ValueKey(track.path),
                              track: track,
                              colorIndex: index,
                            ),
                            title: matchText(track.title),
                            subtitle: matchText(details),
                            trailing: Icon(
                              widget.playOnSelect
                                  ? Icons.play_arrow_rounded
                                  : widget.selectOnly
                                  ? Icons.chevron_right_rounded
                                  : Icons.add_circle_outline_rounded,
                              color: colors.primary,
                            ),
                            onTap: () => select(track),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
