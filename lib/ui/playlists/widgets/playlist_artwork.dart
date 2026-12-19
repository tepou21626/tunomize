import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/playlist.dart';
import 'package:tunomize/ui/core/artwork_editor.dart';
import '../playlist_view_model.dart';

class PlaylistArtwork extends StatelessWidget {
  const PlaylistArtwork(this.playlist, {super.key, this.size = 40});
  final Playlist playlist;
  final double size;

  @override
  Widget build(BuildContext context) {
    final bytes = playlist.image;
    final fallback = Icon(Icons.queue_music_rounded, size: size * .7);
    return SizedBox.square(
      dimension: size,
      child: bytes == null
          ? CircleAvatar(child: fallback)
          : ClipRRect(
              borderRadius: BorderRadius.circular(size * .24),
              child: Image.memory(
                bytes,
                fit: BoxFit.cover,
                cacheWidth: 128,
                errorBuilder: (_, _, _) => fallback,
              ),
            ),
    );
  }
}

class EditablePlaylistArtwork extends StatelessWidget {
  const EditablePlaylistArtwork(this.playlist, {super.key});
  final Playlist playlist;

  static Future<void> edit(BuildContext context, Playlist playlist) async {
    final model = context.read<PlaylistViewModel>();
    final tracks = model.tracksFor(playlist);
    Uint8List? draft;
    final image = await showDialog<Uint8List>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (_, update) => Dialog(
          child: SizedBox(
            width: 348,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    playlist.name,
                    style: Theme.of(dialog).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 16),
                  ArtworkEditor(
                    enabled: true,
                    relatedTracks: tracks,
                    image: draft ?? playlist.image,
                    placeholder: const Icon(
                      Icons.queue_music_rounded,
                      size: 84,
                    ),
                    onChanged: (bytes) => update(() => draft = bytes),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(dialog),
                        child: const Text('Cancel'),
                      ),
                      FilledButton(
                        onPressed: draft == null
                            ? null
                            : () => Navigator.pop(dialog, draft),
                        child: const Text('Save'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (image == null || !context.mounted) return;
    try {
      await model.saveArtwork(playlist, image);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save playlist artwork.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Edit playlist artwork',
    padding: const EdgeInsets.all(4),
    onPressed: () => edit(context, playlist),
    icon: Stack(
      children: [
        PlaylistArtwork(playlist),
        const Positioned(
          right: 0,
          bottom: 0,
          child: CircleAvatar(
            radius: 8,
            child: Icon(Icons.edit_rounded, size: 12),
          ),
        ),
      ],
    ),
  );
}
