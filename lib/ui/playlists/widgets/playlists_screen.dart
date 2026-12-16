import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/playlist.dart';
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
      final count = playlists.length;
      final selectedIndex = playlists.indexWhere(
        (playlist) => playlist.id == selectedPlaylistId,
      );
      return DefaultTabController(
        key: ValueKey(count),
        length: count + 2,
        initialIndex: selectedIndex < 0 ? 0 : selectedIndex + 1,
        child: Column(children: [
          TabBar(isScrollable: true, tabs: [
            const Tab(text: 'Overview'),
            for (final playlist in playlists) Tab(text: playlist.name),
            Tab(child: IconButton(tooltip: 'Create playlist', icon: const Icon(Icons.add), onPressed: () => _create(context))),
          ]),
          Expanded(child: TabBarView(children: [
            _Overview(playlists: playlists),
            for (final playlist in playlists) _PlaylistPage(playlist: playlist),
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
    controller.dispose();
    if (name == null || name.trim().isEmpty || !context.mounted) return;
    try {
      await context.read<PlaylistViewModel>().create(name);
    } catch (_) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('A playlist with that name already exists.')));
    }
  }
}

class _Overview extends StatelessWidget {
  const _Overview({required this.playlists});
  final List<Playlist> playlists;
  @override
  Widget build(BuildContext context) => playlists.isEmpty
      ? const Center(child: Text('Create a playlist with + to get started.'))
      : ListView(padding: const EdgeInsets.all(18), children: [
          Text('Your playlists', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 12),
          for (var i = 0; i < playlists.length; i++) Card(child: ListTile(leading: const CircleAvatar(child: Icon(Icons.queue_music)), title: Text(playlists[i].name), subtitle: Text('${playlists[i].trackPaths.length} tracks'), onTap: () => DefaultTabController.of(context).animateTo(i + 1))),
        ]);
}

class _PlaylistPage extends StatelessWidget {
  const _PlaylistPage({required this.playlist});
  final Playlist playlist;
  @override
  Widget build(BuildContext context) => Consumer<PlaylistViewModel>(builder: (context, vm, _) {
    final tracks = vm.tracksFor(playlist);
    if (tracks.isEmpty) return Center(child: Text('No tracks in ${playlist.name} yet. Add tracks from the collection.'));
    Widget buildTrack(BuildContext context, int index) {
      final track = tracks[index];
      return Card(key: ValueKey(track.path), child: ListTile(
        leading: TrackArtworkWidget(track: track, colorIndex: index),
        title: Row(
          children: [
            SizedBox(
              width: 28,
              child: Text(
                '${index + 1}.',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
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
          ],
        ),
      ));
    }

    if (playlist.isMostPlayed) {
      return ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: tracks.length,
        itemBuilder: buildTrack,
      );
    }
    return ReorderableListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: tracks.length,
      onReorder: (oldIndex, newIndex) => vm.reorder(playlist, oldIndex, newIndex),
      itemBuilder: buildTrack,
    );
  });
}
