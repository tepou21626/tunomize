import 'package:tunomize/ui/core/song_row_content.dart';
import 'package:tunomize/ui/player/widgets/player_metadata.dart';
import 'package:tunomize/ui/core/hover_text.dart';
import 'package:tunomize/ui/core/indexed_scroll.dart';
import 'package:tunomize/ui/core/desktop_hover.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/playlist.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'package:tunomize/ui/core/track_artwork_widget.dart';
import 'package:tunomize/ui/core/track_title_widget.dart';
import 'package:tunomize/ui/playlists/playlist_view_model.dart';

class PlaylistsScreen extends StatelessWidget {
  const PlaylistsScreen({super.key, this.selectedPlaylistId});

  final int? selectedPlaylistId;

  @override
  Widget build(BuildContext context) => Consumer<PlaylistViewModel>(
    builder: (context, vm, _) {
      final playlists = vm.playlists;
      final systemPlaylists = playlists
          .where((playlist) => playlist.isSystemPlaylist)
          .toList();
      final userPlaylists = playlists
          .where((playlist) => !playlist.isSystemPlaylist)
          .toList();
      final orderedPlaylists = [...systemPlaylists, ...userPlaylists];
      final count = orderedPlaylists.length;
      final selectedIndex = orderedPlaylists.indexWhere(
        (playlist) => playlist.id == selectedPlaylistId,
      );
      return DefaultTabController(
        key: ValueKey(count),
        length: count + 2,
        initialIndex: selectedIndex < 0 ? 0 : selectedIndex + 1,
        child: Column(
          children: [
            TabBar(
              isScrollable: true,
              tabs: [
                const Tab(text: 'Overview'),
                for (final playlist in orderedPlaylists)
                  Tab(child: HoverText(playlist.name)),
                Tab(
                  child: IconButton(
                    tooltip: 'Create playlist',
                    icon: const Icon(Icons.add),
                    onPressed: () => createPlaylist(context),
                  ),
                ),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _Overview(
                    systemPlaylists: systemPlaylists,
                    userPlaylists: userPlaylists,
                  ),
                  for (final playlist in orderedPlaylists)
                    _PlaylistPage(playlist: playlist),
                  const SizedBox.shrink(),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

Future<int?> createPlaylist(BuildContext context) async {
  var nameInput = '';
  final name = await showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('New playlist'),
      content: TextField(
        onChanged: (v) => nameInput = v,
        autofocus: true,
        decoration: const InputDecoration(labelText: 'Name'),
        onSubmitted: (value) => Navigator.pop(dialogContext, value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, nameInput),
          child: const Text('Create'),
        ),
      ],
    ),
  );
  if (name == null || name.trim().isEmpty || !context.mounted) return null;
  final model = context.read<PlaylistViewModel>();
  try {
    await model.create(name);
    return model.userPlaylists.firstWhere((p) => p.name == name.trim()).id;
  } catch (error) {
    if (!context.mounted) return null;
    final duplicate = model.playlists.any((p) => p.name == name.trim());
    final message = duplicate
        ? 'A playlist with that name already exists.'
        : error is StateError
        ? error.message
        : 'Could not save the playlist. Please try again.';
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
    return null;
  }
}

class _Overview extends StatelessWidget {
  const _Overview({required this.systemPlaylists, required this.userPlaylists});

  final List<Playlist> systemPlaylists;
  final List<Playlist> userPlaylists;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        Text(
          'System playlists',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < systemPlaylists.length; i++)
          _playlistCard(context, systemPlaylists[i], i + 1),
        const SizedBox(height: 20),
        Text(
          'Your playlists',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 12),
        if (userPlaylists.isEmpty)
          FilledButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('Create playlist'),
            onPressed: () => createPlaylist(context),
          ),
        for (var i = 0; i < userPlaylists.length; i++)
          _playlistCard(
            context,
            userPlaylists[i],
            systemPlaylists.length + i + 1,
          ),
      ],
    );
  }

  Widget _playlistCard(BuildContext context, Playlist playlist, int tabIndex) =>
      DesktopHover.item(
        child: Card(
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            leading: CircleAvatar(
              child: Icon(
                playlist.isSystemPlaylist
                    ? Icons.auto_awesome_rounded
                    : Icons.queue_music,
              ),
            ),
            title: HoverText(playlist.name),
            subtitle: HoverText('${playlist.trackPaths.length} tracks'),
            onTap: () => DefaultTabController.of(context).animateTo(tabIndex),
          ),
        ),
      );
}

enum PlaylistSort { original, title, year, added }

List<Track> sortedPlaylist(List<Track> source, PlaylistSort sort) {
  if (sort == PlaylistSort.original) return source;
  return [...source]..sort((a, b) {
    final result = switch (sort) {
      PlaylistSort.year => (a.year?.year ?? 10000).compareTo(
        b.year?.year ?? 10000,
      ),
      PlaylistSort.added => b.addedAt.compareTo(a.addedAt),
      _ => 0,
    };
    if (result != 0) return result;
    final title = a.title.trim().toLowerCase().compareTo(
      b.title.trim().toLowerCase(),
    );
    return title == 0 ? a.path.compareTo(b.path) : title;
  });
}

class _PlaylistPage extends StatefulWidget {
  const _PlaylistPage({required this.playlist});
  final Playlist playlist;
  @override
  State<_PlaylistPage> createState() => _PlaylistPageState();
}

class _PlaylistPageState extends State<_PlaylistPage>
    with AutomaticKeepAliveClientMixin {
  Playlist get playlist => widget.playlist;
  PlaylistSort sort = PlaylistSort.original;
  @override
  bool get wantKeepAlive => true;
  @override
  Widget build(BuildContext context) {
    super.build(context);
    final vm = context.watch<PlaylistViewModel>();
    final tracks = sortedPlaylist(vm.tracksFor(playlist), sort);
    final manual =
        sort == PlaylistSort.original && !playlist.automaticallyOrdered;
    final labels = {
      PlaylistSort.original: playlist.isSystemPlaylist
          ? 'Default order'
          : 'Index',
      PlaylistSort.title: 'Alphabetical',
      PlaylistSort.year: 'Year',
      PlaylistSort.added: 'Last added',
    };
    Widget buildTrack(BuildContext context, int index) {
      final track = tracks[index];
      final desktop = Theme.of(context).platform == TargetPlatform.windows;
      final theme = Theme.of(context);
      void play() => vm.play(playlist, index, displayed: tracks);
      void edit() => editPlayerTrack(context, track);
      return DesktopHover.item(
        key: ValueKey(track.path),
        child: Card(
          margin: const EdgeInsets.symmetric(vertical: 5),
          color: theme.colorScheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),

          child: InkWell(
            hoverDuration: hoverDuration(context),
            borderRadius: BorderRadius.circular(18),
            mouseCursor: windowsClickCursor,
            onTap: play,
            child: SongRowContent(
              track: track,
              position: index + 1,
              reorderable: manual,
              leading: SongRowArtwork(track: track, colorIndex: index),
              title: desktop
                  ? PlayerLink(
                      track.title,
                      popOnHover: true,
                      style: theme.textTheme.titleMedium,
                      onTap: edit,
                    )
                  : TrackTitleWidget(track: track),
              showYear: sort == PlaylistSort.year,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: vm.isLiked(track) ? 'Unlike song' : 'Like song',
                    onPressed: () => vm.toggleLiked(track),
                    icon: Icon(
                      vm.isLiked(track)
                          ? Icons.favorite
                          : Icons.favorite_border,
                      color: vm.isLiked(track)
                          ? Theme.of(context).colorScheme.error
                          : Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (!playlist.isSystemPlaylist)
                    IconButton(
                      icon: const Icon(Icons.remove_circle_outline),
                      tooltip: 'Remove from playlist',
                      onPressed: () => vm.removeTrack(playlist, track),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final extent =
        92.0 +
        (MediaQuery.textScalerOf(context).scale(16) - 16).clamp(0, 100) * 2.5;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              if (tracks.isNotEmpty)
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: MenuAnchor(
                      menuChildren: [
                        for (final entry in labels.entries)
                          MenuItemButton(
                            leadingIcon: Icon(
                              entry.key == sort ? Icons.check : null,
                            ),
                            onPressed: () => setState(() => sort = entry.key),
                            child: Text(entry.value),
                          ),
                      ],
                      builder: (context, controller, _) => Tooltip(
                        message: 'Sort playlist',
                        child: TextButton.icon(
                          icon: const Icon(Icons.sort),
                          label: Text(
                            labels[sort]!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onPressed: () => controller.isOpen
                              ? controller.close()
                              : controller.open(),
                        ),
                      ),
                    ),
                  ),
                ),
              if (tracks.isEmpty) const Spacer(),
              if (!playlist.isSystemPlaylist)
                IconButton(
                  tooltip: 'Delete playlist',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    final confirmed = await showDialog<bool>(
                      context: context,
                      builder: (c) => AlertDialog(
                        title: const Text('Delete playlist?'),
                        content: Text(
                          'Remove “${playlist.name}”? Your music files will stay on this device.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(c),
                            child: const Text('Cancel'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(c, true),
                            child: const Text('Delete'),
                          ),
                        ],
                      ),
                    );
                    if (confirmed == true) await vm.delete(playlist);
                  },
                ),
              if (!playlist.isSystemPlaylist)
                TextButton.icon(
                  icon: const Icon(Icons.add),
                  label: const Text('Add songs'),
                  onPressed: () => _addSong(context, vm, tracks),
                ),
            ],
          ),
        ),
        Expanded(
          child: tracks.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Text(
                      playlist.isLikedSongs
                          ? 'No liked songs yet. Like tracks in your collection to add them here.'
                          : playlist.isMostRecent
                          ? 'No songs added within your recent window.'
                          : 'No tracks in ${playlist.name} yet.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : IndexedScroll(
                  key: ValueKey(sort),
                  extent: extent,
                  count: tracks.length,
                  label: (i) => switch (sort) {
                    PlaylistSort.title => titleInitial(tracks[i].title),
                    PlaylistSort.year => tracks[i].year?.year.toString() ?? '—',
                    PlaylistSort.added => MaterialLocalizations.of(
                      context,
                    ).formatShortDate(tracks[i].addedAt.toLocal()),
                    _ => '${i + 1} / ${tracks.length}',
                  },
                  builder: (controller) => manual
                      ? ReorderableListView.builder(
                          scrollController: controller,
                          itemExtent: extent,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          buildDefaultDragHandles: false,
                          itemCount: tracks.length,
                          itemBuilder: buildTrack,
                          onReorderItem: (from, to) =>
                              vm.reorder(playlist, from, to),
                        )
                      : ListView.builder(
                          controller: controller,
                          itemExtent: extent,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          itemCount: tracks.length,
                          itemBuilder: buildTrack,
                        ),
                ),
        ),
      ],
    );
  }

  Future<void> _addSong(
    BuildContext context,
    PlaylistViewModel viewModel,
    List<Track> currentTracks,
  ) async {
    final track = await showDialog<Track>(
      context: context,
      builder: (_) => _TrackSearchDialog(
        excludedPaths: currentTracks.map((track) => track.path).toSet(),
      ),
    );
    if (track == null || !context.mounted) return;
    await viewModel.addTrack(playlist, track);
  }
}

enum _TrackSearchField { title, artist, album, genre, year }

extension on _TrackSearchField {
  String get label => switch (this) {
    _TrackSearchField.title => 'Song',
    _TrackSearchField.artist => 'Artist',
    _TrackSearchField.album => 'Album',
    _TrackSearchField.genre => 'Genre',
    _TrackSearchField.year => 'Year',
  };
}

class _TrackSearchDialog extends StatefulWidget {
  const _TrackSearchDialog({required this.excludedPaths});

  final Set<String> excludedPaths;

  @override
  State<_TrackSearchDialog> createState() => _TrackSearchDialogState();
}

class _TrackSearchDialogState extends State<_TrackSearchDialog> {
  final TextEditingController _queryController = TextEditingController();
  final Set<_TrackSearchField> _selectedFields = {
    _TrackSearchField.title,
    _TrackSearchField.artist,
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
      _TrackSearchField.genre: track.genres ?? const [],
      _TrackSearchField.year: [track.year?.year.toString() ?? ''],
    };
    return _selectedFields.any(
      (field) =>
          values[field]!.any((value) => value.toLowerCase().contains(query)),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Add a song'),
    content: SizedBox(
      width: 560,
      height: MediaQuery.sizeOf(context).height * 0.62,
      child: Column(
        children: [
          TextField(
            controller: _queryController,
            autofocus: true,
            decoration: InputDecoration(
              labelText: 'Search your collection',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: IconButton(
                tooltip: 'Clear search',
                onPressed: () {
                  _queryController.clear();
                  setState(() {});
                },
                icon: const Icon(Icons.close_rounded),
              ),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Search in',
              style: Theme.of(context).textTheme.labelLarge,
            ),
          ),
          Wrap(
            spacing: 4,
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
          const SizedBox(height: 6),
          Expanded(
            child: Consumer<CollectionViewModel>(
              builder: (context, collection, _) {
                final query = _queryController.text.trim().toLowerCase();
                final suggestions =
                    collection.tracks
                        .where(
                          (track) =>
                              !widget.excludedPaths.contains(track.path) &&
                              _matches(track, query),
                        )
                        .toList()
                      ..sort((a, b) {
                        final aStarts = a.title.toLowerCase().startsWith(query);
                        final bStarts = b.title.toLowerCase().startsWith(query);
                        if (aStarts != bStarts) return aStarts ? -1 : 1;
                        return a.title.toLowerCase().compareTo(
                          b.title.toLowerCase(),
                        );
                      });
                if (suggestions.isEmpty) {
                  return Center(
                    child: Text(
                      collection.isInitialized
                          ? 'No matching songs found.'
                          : 'Loading your music collection...',
                    ),
                  );
                }
                return ListView.builder(
                  itemCount: suggestions.length > 60 ? 60 : suggestions.length,
                  itemBuilder: (context, index) {
                    final track = suggestions[index];
                    final details = [
                      track.artist,
                      if (track.album?.trim().isNotEmpty == true) track.album!,
                      if (track.year != null) track.year!.year.toString(),
                    ].join(' · ');
                    return ListTile(
                      dense: true,
                      title: HoverText(
                        track.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: HoverText(
                        details,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: const Icon(Icons.add_rounded),
                      onTap: () => Navigator.pop(context, track),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
    ],
  );
}

Future<void> addToPlaylist(BuildContext context, Track track) async {
  final vm = context.read<PlaylistViewModel>();
  var id = vm.userPlaylists.isEmpty
      ? await createPlaylist(context)
      : await showDialog<int>(
          context: context,
          builder: (dialogContext) => SimpleDialog(
            title: const Text('Add to playlist'),
            children: [
              SimpleDialogOption(
                onPressed: () => Navigator.pop(dialogContext, -1),
                child: const Text('+ Create playlist'),
              ),
              for (final playlist in vm.userPlaylists)
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(dialogContext, playlist.id),
                  child: HoverText(playlist.name),
                ),
            ],
          ),
        );
  if (id == -1 && context.mounted) id = await createPlaylist(context);
  if (id == null || !context.mounted) return;
  final playlist = vm.playlists.firstWhere((item) => item.id == id);
  await vm.addTrack(playlist, track);
  if (context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Added to ${playlist.name}')));
  }
}
