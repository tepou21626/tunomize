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
        child: Column(children: [
          TabBar(isScrollable: true, tabs: [
            const Tab(text: 'Overview'),
            for (final playlist in orderedPlaylists) Tab(text: playlist.name),
            Tab(child: IconButton(tooltip: 'Create playlist', icon: const Icon(Icons.add), onPressed: () => _create(context))),
          ]),
          Expanded(child: TabBarView(children: [
            _Overview(
              systemPlaylists: systemPlaylists,
              userPlaylists: userPlaylists,
            ),
            for (final playlist in orderedPlaylists)
              _PlaylistPage(playlist: playlist),
            const SizedBox.shrink(),
          ])),
        ]),
      );
    },
  );

  Future<void> _create(BuildContext context) async {
    final controller = TextEditingController();
    final name = await showDialog<String>(context: context, builder: (dialogContext) => AlertDialog(
      title: const Text('New playlist'),
      content: TextField(controller: controller, autofocus: true, decoration: const InputDecoration(labelText: 'Name'), onSubmitted: (value) => Navigator.pop(dialogContext, value)),
      actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(dialogContext, controller.text), child: const Text('Create'))],
    ));
    if (name == null || name.trim().isEmpty || !context.mounted) return;
    final model = context.read<PlaylistViewModel>();
    try {
      await model.create(name);
    } catch (error) {
      if (!context.mounted) return;
      final duplicate = model.playlists.any((p) => p.name == name.trim());
      final message = duplicate
          ? 'A playlist with that name already exists.'
          : error is StateError
              ? error.message
              : 'Could not save the playlist. Please try again.';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    }
  }
}

class _Overview extends StatelessWidget {
  const _Overview({
    required this.systemPlaylists,
    required this.userPlaylists,
  });

  final List<Playlist> systemPlaylists;
  final List<Playlist> userPlaylists;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        Text('System playlists', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 12),
        for (var i = 0; i < systemPlaylists.length; i++)
          _playlistCard(context, systemPlaylists[i], i + 1),
        const SizedBox(height: 20),
        Text('Your playlists', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 12),
        if (userPlaylists.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text('Create a playlist with + to get started.'),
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
      Card(
        child: ListTile(
          leading: CircleAvatar(
            child: Icon(
              playlist.isSystemPlaylist
                  ? Icons.auto_awesome_rounded
                  : Icons.queue_music,
            ),
          ),
          title: Text(playlist.name),
          subtitle: Text('${playlist.trackPaths.length} tracks'),
          onTap: () => DefaultTabController.of(context).animateTo(tabIndex),
        ),
      );
}

class _PlaylistPage extends StatelessWidget {
  const _PlaylistPage({required this.playlist});
  final Playlist playlist;
  @override
  Widget build(BuildContext context) => Consumer<PlaylistViewModel>(builder: (context, vm, _) {
    final tracks = vm.tracksFor(playlist);
    if (playlist.isMostRecent && tracks.isEmpty) {
      return const Center(child: Text('No songs added in the last 7 days.'));
    }
    if (playlist.isMostPlayed && tracks.isEmpty) {
      return Center(child: Text('No tracks in ${playlist.name} yet.'));
    }
    if (playlist.isLikedSongs && tracks.isEmpty) {
      return const Center(
        child: Text('No liked songs yet. Like tracks in your collection to add them here.'),
      );
    }
    Widget buildTrack(BuildContext context, int index) {
      final track = tracks[index];
      return Card(key: ValueKey(track.path), child: ListTile(
        leading: TrackArtworkWidget(track: track, colorIndex: index),
        title: Row(
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 28),
              child: Text(
                '${index + 1}.',
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(child: TrackTitleWidget(track: track)),
          ],
        ),
        subtitle: Text(playlist.isMostPlayed
            ? '${track.artist} · ${track.playCount} ${track.playCount == 1 ? 'play' : 'plays'}'
            : track.artist),
        onTap: () => vm.play(playlist, index),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: vm.isLiked(track) ? 'Unlike song' : 'Like song',
              onPressed: () => vm.toggleLiked(track),
              icon: Icon(
                vm.isLiked(track) ? Icons.favorite : Icons.favorite_border,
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
            if (!playlist.automaticallyOrdered)
              ReorderableDragStartListener(
                index: index,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 10),
                  child: Icon(Icons.drag_handle_rounded),
                ),
              ),
          ],
        ),
      ));
    }

    if (playlist.automaticallyOrdered) {
      return ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: tracks.length,
        itemBuilder: buildTrack,
      );
    }
    return ReorderableListView.builder(
      padding: const EdgeInsets.all(12),
      buildDefaultDragHandles: false,
      itemCount: tracks.length + (playlist.isSystemPlaylist ? 0 : 1),
      onReorderItem: (oldIndex, newIndex) {
        if (oldIndex < tracks.length) {
          vm.reorder(playlist, oldIndex, newIndex);
        }
      },
      itemBuilder: (context, index) {
        if (index < tracks.length) return buildTrack(context, index);
        return Card(
          key: ValueKey('add-songs-${playlist.id}'),
          child: ListTile(
            leading: const Icon(Icons.add_circle_outline_rounded),
            title: const Text('Add songs'),
            subtitle: const Text('Search your collection'),
            onTap: () => _addSong(context, vm, tracks),
          ),
        );
      },
    );
  });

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
    return _selectedFields.any((field) => values[field]!.any(
      (value) => value.toLowerCase().contains(query),
    ));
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
                final suggestions = collection.tracks
                    .where((track) =>
                        !widget.excludedPaths.contains(track.path) &&
                        _matches(track, query))
                    .toList()
                  ..sort((a, b) {
                    final aStarts = a.title.toLowerCase().startsWith(query);
                    final bStarts = b.title.toLowerCase().startsWith(query);
                    if (aStarts != bStarts) return aStarts ? -1 : 1;
                    return a.title.toLowerCase().compareTo(b.title.toLowerCase());
                  });
                if (suggestions.isEmpty) {
                  return Center(
                    child: Text(collection.isInitialized
                        ? 'No matching songs found.'
                        : 'Loading your music collection...'),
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
                      title: Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(details, maxLines: 1, overflow: TextOverflow.ellipsis),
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
