import 'dart:typed_data';
import 'package:tunomize/ui/core/desktop_hover.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';

class ArtworkPicker extends StatefulWidget {
  const ArtworkPicker({super.key});
  @override
  State<ArtworkPicker> createState() => _ArtworkPickerState();
}

class _ArtworkPickerState extends State<ArtworkPicker> {
  final covers = <Track>[];
  bool loading = true;
  @override
  void initState() {
    super.initState();
    _scan(context.read<CollectionViewModel>());
  }

  Future<void> _scan(CollectionViewModel library) async {
    final albums = <String>{}, images = <int>{};
    for (final track in library.tracks) {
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
        setState(() => covers.add(track));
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
            child: covers.isEmpty
                ? Center(
                    child: Text(
                      loading
                          ? 'Finding artwork…'
                          : 'No artwork in your library yet.',
                    ),
                  )
                : GridView.builder(
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 140,
                          crossAxisSpacing: 8,
                          mainAxisSpacing: 8,
                        ),
                    itemCount: covers.length,
                    itemBuilder: (context, i) {
                      final t = covers[i];
                      return FutureBuilder<Uint8List?>(
                        future: context
                            .read<CollectionViewModel>()
                            .loadTrackArtwork(t),
                        builder: (_, s) {
                          final bytes = s.data;
                          if (bytes == null) return const SizedBox.shrink();
                          return Tooltip(
                            message: t.album ?? t.title,
                            child: InkWell(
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
