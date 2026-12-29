import 'package:tunomize/ui/core/section_reveal.dart';
import 'package:tunomize/data/services/options.dart';
import 'package:tunomize/ui/core/overflow_label.dart';
import 'package:tunomize/ui/core/track_selection.dart';
import 'dart:math';
import 'package:tunomize/ui/core/playback_motion.dart';
import 'package:tunomize/ui/core/navigation_switcher.dart';
import 'package:tunomize/ui/core/album_accent.dart';
import 'package:tunomize/ui/core/album_edit_action_widget.dart';
import 'track_list_view.dart';
import 'collection_detail_header.dart';
import 'package:tunomize/ui/core/indexed_scroll.dart';
import 'dart:typed_data';

import 'package:tunomize/ui/core/desktop_hover.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/album.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'package:tunomize/ui/core/track_list_item_widget.dart';

class AlbumTabView extends StatelessWidget {
  const AlbumTabView({super.key});

  @override
  Widget build(BuildContext context) {
    return NavigationSwitcher(
      child: _content(context, context.watch<CollectionViewModel>()),
    );
  }

  Widget _content(BuildContext context, CollectionViewModel viewModel) {
    final selectedAlbum = viewModel.selectedAlbum;
    if (selectedAlbum != null) {
      return AlbumDetailView(
        key: ValueKey(selectedAlbum.name),
        album: selectedAlbum,
      );
    }

    if (viewModel.albums.isEmpty) {
      return Center(
        child: Text(
          viewModel.isInitialized
              ? 'Albums will appear when tracks have album information.'
              : 'Loading albums…',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }

    return ListenableBuilder(
      listenable: options,
      builder: (_, _) {
        final layout = Option.albumLayout.value;
        const names = ['List', 'Small grid', 'Medium grid', 'Large grid'];
        return Column(
          children: [
            Row(
              children: [
                const SizedBox(width: 16),
                Expanded(child: Text('${viewModel.albums.length} albums')),
                PopupMenuButton<int>(
                  tooltip: 'Album layout',
                  initialValue: layout,
                  onSelected: Option.albumLayout.set,
                  itemBuilder: (_) => [
                    for (final (i, name) in names.indexed)
                      CheckedPopupMenuItem(
                        value: i,
                        checked: i == layout,
                        child: Text(name),
                      ),
                  ],
                  child: DesktopHover.item(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Icon(
                            layout == 0
                                ? Icons.view_list_rounded
                                : Icons.grid_view_rounded,
                          ),
                          const SizedBox(width: 8),
                          Text(names[layout]),
                          const Icon(Icons.arrow_drop_down),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Positioned.fill(
                    child: NavigationSwitcher(
                      child: LayoutBuilder(
                        key: ValueKey(layout),
                        builder: (context, constraints) {
                          final items = viewModel.albums;
                          if (layout == 0) {
                            return IndexedScroll(
                              key: const PageStorageKey('albumList'),
                              count: items.length,
                              extent: 84,
                              label: (i) => titleInitial(items[i].name),
                              builder: (controller) => SectionReveal(
                                builder: (reveal) => ListView.builder(
                                  controller: controller,
                                  itemCount: items.length,
                                  itemExtent: 84,
                                  padding: const EdgeInsets.only(bottom: 96),
                                  itemBuilder: (_, i) {
                                    final album = items[i];
                                    return reveal(
                                      i,
                                      ListTile(
                                        leading: SizedBox.square(
                                          dimension: 56,
                                          child: ClipRRect(
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                            child: _AlbumArtwork(data: album),
                                          ),
                                        ),
                                        title: Text(
                                          album.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        subtitle: Text(
                                          '${album.songs.length} ${album.songs.length == 1 ? "song" : "songs"}',
                                        ),
                                        onTap: () =>
                                            viewModel.openAlbum(album.name),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            );
                          }
                          final columns =
                              (constraints.maxWidth /
                                      [1, 136, 192, 264][layout])
                                  .floor()
                                  .clamp(layout == 3 ? 1 : 2, 9)
                                  .toInt();

                          return IndexedScroll(
                            key: PageStorageKey(layout),
                            count: (items.length / columns).ceil(),
                            extent:
                                (constraints.maxWidth -
                                        32 -
                                        14 * (columns - 1)) /
                                    columns /
                                    0.76 +
                                16,
                            label: (i) => titleInitial(items[i * columns].name),
                            builder: (controller) => SectionReveal(
                              builder: (reveal) => GridView.builder(
                                controller: controller,
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  16,
                                  16,
                                  96,
                                ),
                                gridDelegate:
                                    SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: columns,
                                      crossAxisSpacing: 14,
                                      mainAxisSpacing: 16,
                                      childAspectRatio: 0.76,
                                    ),
                                itemCount: viewModel.albums.length,
                                itemBuilder: (context, index) {
                                  final album = viewModel.albums[index];
                                  return reveal(
                                    index,
                                    _AlbumCard(
                                      album: album,
                                      onTap: () =>
                                          viewModel.openAlbum(album.name),
                                    ),
                                  );
                                },
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  FloatingLibraryActions(
                    children: [
                      FloatingActionButton.extended(
                        heroTag: null,
                        tooltip: 'Play a random album',
                        icon: const Icon(Icons.casino_outlined),
                        label: const Text('Random album'),
                        onPressed: () {
                          final items = viewModel.albums;
                          final selected =
                              items[Random().nextInt(items.length)];
                          viewModel.openAlbum(selected.name);
                          viewModel.playCollection(
                            selected.songs,
                            shuffled: false,
                          );
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _AlbumCard extends StatefulWidget {
  const _AlbumCard({required this.album, required this.onTap});

  final Album album;
  final VoidCallback onTap;

  @override
  State<_AlbumCard> createState() => _AlbumCardState();
}

class _AlbumCardState extends State<_AlbumCard> {
  bool hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final album = widget.album;
    return AlbumAccent(
      album: album,
      active: hovered,
      child: DesktopHover(
        radius: 20,
        child: Material(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            hoverColor: Colors.transparent,
            mouseCursor: windowsClickCursor,
            onTap: widget.onTap,
            onHover: (value) => setState(() => hovered = value),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(15),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          AnimatedScale(
                            scale: hovered ? 1.055 : 1,
                            duration: motionDuration(context, 220),
                            curve: Curves.easeOutCubic,
                            child: _AlbumArtwork(data: album),
                          ),
                          if (hovered)
                            Center(
                              child: IconButton.filled(
                                tooltip: 'Play album',
                                icon: const Icon(Icons.play_arrow_rounded),
                                onPressed: () => context
                                    .read<CollectionViewModel>()
                                    .playCollection(
                                      album.songs,
                                      shuffled: false,
                                    ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Builder(
                    builder: (context) => AnimatedDefaultTextStyle(
                      duration: hoverDuration(context),
                      style: Theme.of(context).textTheme.titleSmall!.copyWith(
                        fontWeight: FontWeight.w700,
                        color: hovered
                            ? Theme.of(context).colorScheme.primary
                            : colors.onSurface,
                      ),
                      child: OverflowLabel(
                        album.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${album.songs.length} ${album.songs.length == 1 ? 'song' : 'songs'}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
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

class _AlbumArtwork extends StatelessWidget {
  const _AlbumArtwork({required this.data});

  final Album data;
  String get album => data.name;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (data.songs.isEmpty && data.image == null) return _placeholder(colors);
    return FutureBuilder<Uint8List?>(
      future: data.image != null
          ? null
          : context.read<CollectionViewModel>().loadTrackArtwork(
              data.songs.first,
            ),
      builder: (_, snapshot) {
        final image = data.image ?? snapshot.data;
        if (image == null &&
            snapshot.connectionState == ConnectionState.waiting) {
          return ColoredBox(color: colors.surfaceContainerHighest);
        }
        if (image == null) return _placeholder(colors);
        return Image.memory(
          image,
          cacheWidth: 600,
          frameBuilder: (context, child, frame, sync) => sync
              ? child
              : AnimatedOpacity(
                  opacity: frame == null ? 0 : 1,
                  duration: motionDuration(context, 180),
                  child: child,
                ),
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => _placeholder(colors),
        );
      },
    );
  }

  Widget _placeholder(ColorScheme colors) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [colors.tertiaryContainer, colors.primaryContainer],
      ),
    ),
    child: Stack(
      fit: StackFit.expand,
      children: [
        Center(
          child: Icon(
            Icons.album_rounded,
            size: 68,
            color: colors.onPrimaryContainer.withValues(alpha: 0.72),
          ),
        ),
        Positioned(
          left: 10,
          bottom: 8,
          child: Text(
            album.isEmpty ? '?' : album[0].toUpperCase(),
            style: TextStyle(
              color: colors.onPrimaryContainer.withValues(alpha: 0.55),
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    ),
  );
}

class AlbumDetailView extends StatelessWidget {
  const AlbumDetailView({super.key, required this.album});

  final Album album;

  @override
  Widget build(BuildContext context) =>
      TrackSelection(child: _content(context));
  Widget _content(BuildContext context) {
    return Consumer<CollectionViewModel>(
      builder: (context, viewModel, _) {
        final songs = album.songs;
        final multipleDiscs =
            songs.isNotEmpty && songs.first.albumDisc != songs.last.albumDisc;
        return CustomScrollView(
          slivers: [
            AlbumAccent(
              album: album,
              child: CollectionDetailHeader(
                onEdit: () => showAlbumEditDialog(context, album),
                name: album.name,
                isArtist: false,
                artwork: _AlbumArtwork(data: album),
                songs: album.songs,
                onBack: viewModel.closeAlbum,
              ),
            ),
            SliverPadding(
              padding: TrackListView.listPadding,
              sliver: SliverList.builder(
                itemCount: album.songs.length,
                itemBuilder: (context, index) {
                  final trackIndex = viewModel.tracks.indexWhere(
                    (track) => track.path == album.songs[index].path,
                  );
                  if (trackIndex < 0) return const SizedBox.shrink();
                  final row = TrackListItemWidget(
                    trackIndex: trackIndex,
                    onPlay: () =>
                        viewModel.selectTrack(index, source: album.songs),
                  );
                  final disc = songs[index].albumDisc;
                  if (!multipleDiscs ||
                      (index > 0 && songs[index - 1].albumDisc == disc)) {
                    return row;
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
                        child: Semantics(
                          header: true,
                          child: Text(
                            'Disc $disc',
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(
                                  color: Theme.of(context).colorScheme.primary,
                                  fontWeight: FontWeight.bold,
                                ),
                          ),
                        ),
                      ),
                      row,
                    ],
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}
