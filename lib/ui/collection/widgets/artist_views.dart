import 'package:tunomize/ui/core/indexed_scroll.dart';
import 'dart:typed_data';

import 'package:tunomize/ui/core/desktop_hover.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/artist.dart';
import 'package:tunomize/ui/core/artist_edit_action_widget.dart';
import 'package:tunomize/ui/core/track_list_item_widget.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';

class ArtistTabView extends StatelessWidget {
  const ArtistTabView({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<CollectionViewModel>(
      builder: (context, viewModel, _) {
        final selectedArtist = viewModel.selectedArtist;
        if (selectedArtist != null) {
          return ArtistDetailView(artist: selectedArtist);
        }

        if (viewModel.artists.isEmpty) {
          return Center(
            child: Text(
              viewModel.isInitialized
                  ? 'Artists will appear when music is added to your library.'
                  : 'Loading artists…',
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
                  final items = viewModel.artists;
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
                      itemCount: viewModel.artists.length,
                      itemBuilder: (context, index) {
                        final artist = viewModel.artists[index];
                        return _ArtistCard(
                          artist: artist,
                          onTap: () => viewModel.openArtist(artist.name),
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

class _ArtistCard extends StatelessWidget {
  const _ArtistCard({required this.artist, required this.onTap});

  final Artist artist;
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
                    child: _ArtistArtwork(
                      artist: artist.name,
                      image: artist.image,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  artist.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 3),
                Text(
                  '${artist.songs.length} ${artist.songs.length == 1 ? 'song' : 'songs'}',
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

class _ArtistArtwork extends StatelessWidget {
  const _ArtistArtwork({required this.artist, this.image});

  final String artist;
  final Uint8List? image;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (image != null) {
      return Image.memory(
        image!,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _placeholder(colors),
      );
    }
    return _placeholder(colors);
  }

  Widget _placeholder(ColorScheme colors) => Container(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [colors.primaryContainer, colors.tertiaryContainer],
      ),
    ),
    child: Stack(
      fit: StackFit.expand,
      children: [
        Center(
          child: Icon(
            Icons.person_rounded,
            size: 68,
            color: colors.onPrimaryContainer.withValues(alpha: 0.72),
          ),
        ),
        Positioned(
          left: 10,
          bottom: 8,
          child: Text(
            artist[0].toUpperCase(),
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

class ArtistDetailView extends StatelessWidget {
  const ArtistDetailView({super.key, required this.artist});

  final Artist artist;

  @override
  Widget build(BuildContext context) {
    return Consumer<CollectionViewModel>(
      builder: (context, viewModel, _) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 20, 12),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'All artists',
                  onPressed: viewModel.closeArtist,
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
                ArtistEditActionWidget(
                  artistName: artist.name,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: SizedBox(
                      width: 68,
                      height: 68,
                      child: _ArtistArtwork(
                        artist: artist.name,
                        image: artist.image,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ArtistEditActionWidget(
                        artistName: artist.name,
                        child: Text(
                          artist.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${artist.songs.length} ${artist.songs.length == 1 ? 'song' : 'songs'}',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView.builder(
              itemCount: artist.songs.length,
              itemBuilder: (context, index) {
                final trackIndex = viewModel.tracks.indexWhere(
                  (track) => track.path == artist.songs[index].path,
                );
                if (trackIndex < 0) return const SizedBox.shrink();
                return TrackListItemWidget(
                  trackIndex: trackIndex,
                  onPlay: () =>
                      viewModel.selectTrack(index, source: artist.songs),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
