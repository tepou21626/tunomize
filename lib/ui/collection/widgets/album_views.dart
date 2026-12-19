import 'package:tunomize/ui/core/indexed_scroll.dart';
import 'dart:typed_data';

import 'package:tunomize/ui/core/desktop_hover.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/album.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'package:tunomize/ui/core/album_edit_action_widget.dart';
import 'package:tunomize/ui/core/track_list_item_widget.dart';

class AlbumTabView extends StatelessWidget {
  const AlbumTabView({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<CollectionViewModel>(
      builder: (context, viewModel, _) {
        final selectedAlbum = viewModel.selectedAlbum;
        if (selectedAlbum != null) return AlbumDetailView(album: selectedAlbum);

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

        return Column(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final columns = (constraints.maxWidth / 176)
                      .floor()
                      .clamp(2, 6)
                      .toInt();
                  final items = viewModel.albums;
                  return IndexedScroll(
                    count: (items.length / columns).ceil(),
                    extent:
                        (constraints.maxWidth - 32 - 14 * (columns - 1)) /
                            columns /
                            0.76 +
                        16,
                    label: (i) => titleInitial(items[i * columns].name),
                    builder: (controller) => GridView.builder(
                      controller: controller,
                      padding: const EdgeInsets.all(16),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        crossAxisSpacing: 14,
                        mainAxisSpacing: 16,
                        childAspectRatio: 0.76,
                      ),
                      itemCount: viewModel.albums.length,
                      itemBuilder: (context, index) {
                        final album = viewModel.albums[index];
                        return _AlbumCard(
                          album: album,
                          onTap: () => viewModel.openAlbum(album.name),
                        );
                      },
                    ),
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

class _AlbumCard extends StatelessWidget {
  const _AlbumCard({required this.album, required this.onTap});

  final Album album;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DesktopHover(
      radius: 20,
      child: Material(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          mouseCursor: windowsClickCursor,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(15),
                    child: _AlbumArtwork(data: album),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  album.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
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
    return FutureBuilder<Uint8List?>(
      future: context.read<CollectionViewModel>().loadTrackArtwork(
        data.songs.first,
      ),
      builder: (_, snapshot) {
        final image = data.image ?? snapshot.data;
        if (image == null) return _placeholder(colors);
        return Image.memory(
          image,
          cacheWidth: 480,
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
  Widget build(BuildContext context) {
    return Consumer<CollectionViewModel>(
      builder: (context, viewModel, _) => CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 20, 12),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'All albums',
                    onPressed: viewModel.closeAlbum,
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                  AlbumEditActionWidget(
                    albumName: album.name,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: SizedBox(
                        width: 68,
                        height: 68,
                        child: _AlbumArtwork(data: album),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AlbumEditActionWidget(
                          albumName: album.name,
                          child: Text(
                            album.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${album.songs.length} ${album.songs.length == 1 ? 'song' : 'songs'}',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SliverToBoxAdapter(child: Divider(height: 1)),
          SliverList.builder(
            itemCount: album.songs.length,
            itemBuilder: (context, index) {
              final trackIndex = viewModel.tracks.indexWhere(
                (track) => track.path == album.songs[index].path,
              );
              if (trackIndex < 0) return const SizedBox.shrink();
              return TrackListItemWidget(
                trackIndex: trackIndex,
                onPlay: () => viewModel.selectTrack(index, source: album.songs),
              );
            },
          ),
        ],
      ),
    );
  }
}
