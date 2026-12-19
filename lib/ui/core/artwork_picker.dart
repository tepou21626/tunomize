import 'dart:typed_data';
import 'package:tunomize/ui/core/desktop_hover.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';

class ArtworkPicker extends StatefulWidget {
  const ArtworkPicker({super.key, required this.relatedTracks});
  final List<Track> relatedTracks;
  @override
  State<ArtworkPicker> createState() => _ArtworkPickerState();
}

typedef _Cover = ({String label, Future<Uint8List?> Function() load});

class _ArtworkPickerState extends State<ArtworkPicker> {
  final related = <_Cover>[];
  final covers = <_Cover>[];
  bool loading = true;
  @override
  void initState() {
    super.initState();
    _scan(context.read<CollectionViewModel>());
  }

  Future<void> _scan(CollectionViewModel library) async {
    final albums = <String>{}, images = <int>{};
    String key(String? name) => name?.trim().toLowerCase() ?? '';
    final artists = widget.relatedTracks.map((t) => key(t.artist)).toSet()
      ..remove('');
    final names = widget.relatedTracks.map((t) => key(t.album)).toSet()
      ..remove('');
    final paths = widget.relatedTracks.map((t) => t.path).toSet();
    bool matches(Track t) =>
        paths.contains(t.path) ||
        artists.contains(key(t.artist)) ||
        names.contains(key(t.album));
    void addImage(String label, Uint8List? bytes) {
      if (bytes != null &&
          bytes.isNotEmpty &&
          images.add(Object.hashAll(bytes))) {
        related.add((label: label, load: () async => bytes));
      }
    }

    for (final album in library.albums) {
      if (names.contains(key(album.name))) addImage(album.name, album.image);
    }
    for (final artist in library.artists) {
      if (artists.contains(key(artist.name))) {
        addImage(artist.name, artist.image);
      }
    }
    // Scan matches first so duplicate artwork stays in the related section.
    final libraryTracks = library.tracks;
    final tracks = libraryTracks.where((t) => !paths.contains(t.path));
    for (final track
        in libraryTracks
            .where((t) => paths.contains(t.path))
            .followedBy(tracks.where(matches))
            .followedBy(tracks.where((t) => !matches(t)))) {
      final album = track.album?.trim().toLowerCase() ?? '';
      if (track.artworkRevision == 0 &&
          album.isNotEmpty &&
          !albums.add(album)) {
        continue;
      }
      final bytes = await library.loadTrackArtwork(track);
      if (!mounted) return;
      if (bytes != null &&
          bytes.isNotEmpty &&
          images.add(Object.hashAll(bytes))) {
        setState(
          () => (matches(track) ? related : covers).add((
            label: track.album ?? track.title,
            load: () => library.loadTrackArtwork(track),
          )),
        );
      }
    }
    if (mounted) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Existing artwork'),
    content: SizedBox(
      width: 500,
      height: MediaQuery.sizeOf(context).height * .52,
      child: Column(
        children: [
          if (loading) const LinearProgressIndicator(),
          Expanded(
            child: covers.isEmpty && related.isEmpty
                ? Center(
                    child: Text(
                      loading
                          ? 'Finding artwork\u2026'
                          : 'No artwork in your library yet.',
                    ),
                  )
                : CustomScrollView(
                    slivers: [
                      if (related.isNotEmpty) ...[
                        _heading('Related'),
                        _grid(related),
                        if (covers.isNotEmpty) _heading('Other artwork'),
                      ],
                      if (covers.isNotEmpty) _grid(covers),
                    ],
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

  Widget _heading(String text) => SliverToBoxAdapter(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    ),
  );

  Widget _grid(List<_Cover> items) => SliverGrid.builder(
    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: 140,
      crossAxisSpacing: 8,
      mainAxisSpacing: 8,
    ),
    itemCount: items.length,

    itemBuilder: (context, i) => _ArtworkTile(cover: items[i]),
  );
}

class _ArtworkTile extends StatefulWidget {
  const _ArtworkTile({required this.cover});
  final _Cover cover;

  @override
  State<_ArtworkTile> createState() => _ArtworkTileState();
}

class _ArtworkTileState extends State<_ArtworkTile> {
  // The scan only appends covers. Reuse the load until this tile scrolls away.
  late final _image = widget.cover.load();

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List?>(
    future: _image,
    builder: (_, s) {
      final bytes = s.data;
      if (bytes == null) return const SizedBox.shrink();
      return Tooltip(
        message: widget.cover.label,
        child: InkWell(
          hoverColor: Colors.transparent,
          mouseCursor: windowsClickCursor,
          onTap: () => Navigator.pop(context, bytes),
          child: DesktopHover(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.memory(
                bytes,
                cacheWidth: 240,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) =>
                    const Icon(Icons.broken_image_outlined),
              ),
            ),
          ),
        ),
      );
    },
  );
}
