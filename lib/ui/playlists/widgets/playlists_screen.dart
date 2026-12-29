import 'package:tunomize/ui/core/ui_metrics.dart';
import 'package:tunomize/ui/player/widgets/clips_dialog.dart';
import 'package:tunomize/ui/core/section_reveal.dart';
import 'package:tunomize/ui/core/section_title.dart';
import 'package:tunomize/ui/core/track_selection.dart';
import 'package:tunomize/ui/core/track_sort.dart';
import 'package:tunomize/ui/core/playback_motion.dart';
import 'package:tunomize/ui/collection/widgets/collection_detail_header.dart';
import 'package:tunomize/ui/core/song_row_content.dart';
import 'package:tunomize/ui/player/widgets/player_metadata.dart';
import 'package:tunomize/ui/core/hover_text.dart';
import 'package:tunomize/ui/core/indexed_scroll.dart';
import 'package:tunomize/ui/core/desktop_hover.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tunomize/ui/core/dialog_heading.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/playlist.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/core/track_search_dialog.dart';
import 'package:tunomize/ui/core/track_artwork_widget.dart';
import 'package:tunomize/ui/core/track_title_widget.dart';
import 'package:tunomize/ui/playlists/playlist_view_model.dart';
import 'system_playlist_icon.dart';
import 'smart_dialog.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'playlist_artwork.dart';

class PlaylistsScreen extends StatelessWidget {
  const PlaylistsScreen({super.key, this.selectedPlaylistId});

  final int? selectedPlaylistId;

  @override
  Widget build(BuildContext context) => Consumer<PlaylistViewModel>(
    builder: (context, vm, _) {
      final playlists = vm.playlists;
      // A rescan can change which saved paths resolve, even for manual playlists.
      context.watch<CollectionViewModel?>();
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
        length: count + 1,
        animationDuration: motionDuration(context, 320),
        initialIndex: selectedIndex < 0 ? 0 : selectedIndex + 1,
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TabBar(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    indicatorPadding: const EdgeInsets.symmetric(
                      horizontal: 3,
                      vertical: 4,
                    ),
                    splashBorderRadius: const BorderRadius.all(
                      Radius.circular(16),
                    ),
                    isScrollable: true,
                    tabs: [
                      const Tab(text: 'Overview'),
                      for (final playlist in orderedPlaylists)
                        Tab(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (playlist.isSystemPlaylist) ...[
                                SystemPlaylistIcon(playlist, compact: true),
                                const SizedBox(width: 6),
                              ] else if (playlist.rule != null) ...[
                                const Icon(Icons.auto_awesome, size: 18),
                                const SizedBox(width: 6),
                              ] else if (playlist.image != null) ...[
                                PlaylistArtwork(playlist, size: 22),
                                const SizedBox(width: 6),
                              ],
                              HoverText(playlist.name),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Liked Clips',
                  icon: const Icon(Icons.content_cut),
                  onPressed: () => showClips(context),
                ),
                IconButton(
                  tooltip: 'Create playlist',
                  icon: const Icon(Icons.add),
                  onPressed: () => createPlaylist(context),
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
                    TrackSelection(
                      key: ValueKey(playlist.id),
                      child: _PlaylistPage(playlist: playlist),
                    ),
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
    final library = context.read<CollectionViewModel?>();
    // Share one lookup across cards instead of indexing the library per playlist.
    final available = library?.tracks.map((track) => track.path).toSet();
    int count(Playlist list) => available == null
        ? context.read<PlaylistViewModel>().tracksFor(list).length
        : list.trackPaths.where(available.contains).length;
    return SectionReveal.list(
      padding: const EdgeInsets.all(18),
      children: [
        SectionTitle(
          'System playlists',
          Icons.auto_awesome_rounded,
          alternate: false,
          count: systemPlaylists.length,
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < systemPlaylists.length; i++)
          _playlistCard(
            context,
            systemPlaylists[i],
            i + 1,
            count(systemPlaylists[i]),
          ),
        const SizedBox(height: 20),
        SectionTitle(
          'Your playlists',
          Icons.queue_music_rounded,
          alternate: true,
          count: userPlaylists.length,
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < userPlaylists.length; i++)
          _playlistCard(
            context,
            userPlaylists[i],
            systemPlaylists.length + i + 1,
            count(userPlaylists[i]),
          ),
        if (userPlaylists.isNotEmpty) const SizedBox(height: 12),
        OutlinedButton.icon(
          icon: const Icon(Icons.auto_awesome),
          label: const Text('Create smart playlist'),
          onPressed: () => smartDialog(context),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          icon: const Icon(Icons.add),
          label: const Text('Create playlist'),
          onPressed: () => createPlaylist(context),
        ),
      ],
    );
  }

  Widget _playlistCard(
    BuildContext context,
    Playlist playlist,
    int tabIndex,
    int songCount,
  ) => DesktopHover.item(
    child: Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        leading: playlist.isSystemPlaylist
            ? SystemPlaylistIcon(playlist)
            : PlaylistArtwork(playlist),
        title: HoverText(playlist.name),
        mouseCursor: SystemMouseCursors.click,
        trailing: Icon(
          Icons.chevron_right_rounded,
          color: Theme.of(context).colorScheme.primary,
        ),
        subtitle: HoverText(
          '${playlist.rule == null ? "" : "Smart · "}$songCount ${songCount == 1 ? "song" : "songs"}',
        ),
        onTap: () => DefaultTabController.of(context).animateTo(tabIndex),
      ),
    ),
  );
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
      return SelectableTrack(
        track: track,
        key: ValueKey(track.path),
        child: DesktopHover.item(
          child: Card(
            elevation: 0,
            margin: const EdgeInsets.symmetric(vertical: 3),
            color: theme.colorScheme.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(UiMetrics.rowRadius),
            ),

            child: InkWell(
              hoverDuration: hoverDuration(context),
              borderRadius: BorderRadius.circular(UiMetrics.rowRadius),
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
                      icon: LikeIcon(vm.isLiked(track)),
                    ),
                    if (!playlist.isSystemPlaylist && playlist.rule == null)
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
        ),
      );
    }

    final extent = UiMetrics.songExtent(context);
    final toolbar = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          if (tracks.isNotEmpty)
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: TrackSortButton(
                  labels: labels,
                  sort: sort,
                  tooltip: 'Sort playlist',
                  onSelected: (value) => setState(() => sort = value),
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
          if (playlist.rule != null)
            TextButton.icon(
              icon: const Icon(Icons.auto_awesome),
              label: const Text('Edit rules'),
              onPressed: () => smartDialog(context, playlist),
            )
          else if (!playlist.isSystemPlaylist)
            TextButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('Add songs'),
              onPressed: () => _addSong(context, vm, tracks),
            ),
        ],
      ),
    );
    final header = CollectionDetailHeader.playlist(
      name: playlist.name,
      songs: tracks,
      onBack: () => DefaultTabController.of(context).animateTo(0),
      onEdit: playlist.isSystemPlaylist
          ? null
          : () => editPlaylistArtwork(context, playlist),
      artwork: playlist.isSystemPlaylist
          ? FittedBox(child: SystemPlaylistIcon(playlist))
          : playlist.image == null
          ? ColoredBox(
              color: Theme.of(context).colorScheme.tertiaryContainer,
              child: const Center(
                child: Icon(Icons.queue_music_rounded, size: 64),
              ),
            )
          : Image.memory(
              playlist.image!,
              fit: BoxFit.cover,
              cacheWidth: 512,
              errorBuilder: (_, _, _) => const Icon(Icons.queue_music_rounded),
            ),
    );
    double leadingExtent = 0;
    return IndexedScroll(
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
      leadingExtent: () => leadingExtent,
      builder: (controller) => CustomScrollView(
        controller: controller,
        slivers: [
          header,
          SliverToBoxAdapter(child: toolbar),
          if (tracks.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Text(
                    playlist.rule != null
                        ? 'No matching songs. Edit rules to change the selection.'
                        : playlist.isLikedSongs
                        ? 'No liked songs yet. Like tracks in your library to add them here.'
                        : playlist.isMostRecent
                        ? 'No songs added within your recent window.'
                        : 'No tracks in ${playlist.name} yet.',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            )
          else
            SliverLayoutBuilder(
              builder: (_, constraints) {
                leadingExtent = constraints.precedingScrollExtent;
                return SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    12,
                    0,
                    12,
                    TrackSelection.active(context) ? 96 : 0,
                  ),
                  sliver: manual
                      ? SliverReorderableList(
                          itemExtent: extent,
                          itemCount: tracks.length,
                          itemBuilder: buildTrack,
                          onReorderItem: (from, to) =>
                              vm.reorder(playlist, from, to),
                        )
                      : SliverFixedExtentList.builder(
                          itemExtent: extent,
                          itemCount: tracks.length,
                          itemBuilder: buildTrack,
                        ),
                );
              },
            ),
        ],
      ),
    );
  }

  Future<void> _addSong(
    BuildContext context,
    PlaylistViewModel viewModel,
    List<Track> currentTracks,
  ) async {
    final track = await showDialog<Track>(
      context: context,
      builder: (_) => TrackSearchDialog(
        excludedPaths: currentTracks.map((track) => track.path).toSet(),
      ),
    );
    if (track == null || !context.mounted) return;
    await viewModel.addTrack(playlist, track);
  }
}

Future<void> addToPlaylist(BuildContext context, Track track) async {
  await addTracksToPlaylist(context, [track]);
}

Future<bool> addTracksToPlaylist(
  BuildContext context,
  List<Track> tracks,
) async {
  final vm = context.read<PlaylistViewModel>();
  var id = vm.userPlaylists.isEmpty
      ? await createPlaylist(context)
      : await showDialog<int>(
          context: context,
          builder: (dialogContext) => SimpleDialog(
            title: const DialogHeading(Text('Add to playlist')),
            children: [
              ListTile(
                onTap: () => Navigator.pop(dialogContext, -1),
                title: const Text('+ Create playlist'),
              ),
              for (final playlist in vm.userPlaylists)
                ListTile(
                  onTap: () => Navigator.pop(dialogContext, playlist.id),
                  title: HoverText(playlist.name),
                ),
            ],
          ),
        );
  if (id == -1 && context.mounted) id = await createPlaylist(context);
  if (id == null || id == -1) return false;
  final playlist = vm.playlists.firstWhere((item) => item.id == id);
  await vm.addTracks(playlist, tracks);
  if (context.mounted) {
    final after = vm.playlists.where((p) => p.id == id).firstOrNull;
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(
                Icons.check_circle_outline,
                color: Theme.of(context).colorScheme.onInverseSurface,
              ),
              const SizedBox(width: 10),
              Expanded(child: Text('Added to ${playlist.name}')),
            ],
          ),
          action:
              after == null ||
                  after.trackPaths.length <= playlist.trackPaths.length
              ? null
              : SnackBarAction(
                  label: 'Undo',
                  onPressed: () async {
                    final restored = await vm.undoAddition(playlist, after);
                    if (!restored && messenger.mounted) {
                      messenger.showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Playlist changed. Review the songs in Playlists.',
                          ),
                        ),
                      );
                    }
                  },
                ),
        ),
      );
  }
  return true;
}
