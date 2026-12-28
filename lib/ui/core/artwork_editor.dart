import 'package:tunomize/domain/models/track.dart';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tunomize/ui/core/dialog_heading.dart';
import 'artwork_picker.dart';
import 'online_artwork_dialog.dart';
import 'player_hover.dart';

enum _Source { file, existing, online }

class ArtworkEditor extends StatefulWidget {
  const ArtworkEditor({
    super.key,
    required this.enabled,
    required this.relatedTracks,
    required this.image,
    required this.onChanged,
    this.original,
    this.search,
    this.placeholder = const Icon(Icons.album_rounded, size: 84),
  });

  final ArtworkLookup? search;
  final List<Track> relatedTracks;
  final bool enabled;
  final Uint8List? image;
  final Future<Uint8List?>? original;
  final Widget placeholder;
  final ValueChanged<Uint8List> onChanged;

  @override
  State<ArtworkEditor> createState() => _ArtworkEditorState();
}

class _ArtworkEditorState extends State<ArtworkEditor> {
  bool _artworkHovered = false;
  Future<void> _pick() async {
    final source = await showDialog<_Source>(
      context: context,
      builder: (c) => SimpleDialog(
        title: const DialogHeading(Text('Edit artwork')),
        children: [
          ListTile(
            onTap: () => Navigator.pop(c, _Source.file),
            title: const Text('From file'),
          ),
          ListTile(
            onTap: () => Navigator.pop(c, _Source.existing),
            title: const Text('From existing artwork'),
          ),
          if (widget.search != null)
            ListTile(
              onTap: () => Navigator.pop(c, _Source.online),
              title: const Text('Search online'),
            ),
        ],
      ),
    );
    if (source == null || !mounted) return;
    try {
      final bytes = source == _Source.file
          ? await (await FilePicker.pickFile(
              type: FileType.image,
            ))?.readAsBytes()
          : await showDialog<Uint8List>(
              context: context,
              builder: (_) => source == _Source.online
                  ? OnlineArtworkDialog(search: widget.search!)
                  : ArtworkPicker(relatedTracks: widget.relatedTracks),
            );
      if (bytes == null || !mounted) return;
      if (bytes.length > 8 * 1024 * 1024) throw const FormatException();
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: 96);
      try {
        (await codec.getNextFrame()).image.dispose();
      } finally {
        codec.dispose();
      }
      if (mounted) widget.onChanged(bytes);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Choose a readable image up to 8 MB.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => TextButton(
    onHover: (value) => setState(() => _artworkHovered = value),
    style: TextButton.styleFrom(
      overlayColor: Colors.transparent,
      foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ).copyWith(foregroundBuilder: (_, _, child) => child!),
    onPressed: !widget.enabled ? null : _pick,
    child: Column(
      children: [
        CoverPop(
          hovered: _artworkHovered && widget.enabled,
          child: SizedBox.square(
            dimension: 124,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: FutureBuilder<Uint8List?>(
                future: widget.original,
                builder: (_, snap) {
                  final bytes = widget.image ?? snap.data;
                  final placeholder = widget.placeholder;
                  return bytes == null
                      ? placeholder
                      : Image.memory(
                          bytes,
                          cacheWidth: 360,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => placeholder,
                        );
                },
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.edit_outlined, size: 16),
            const SizedBox(width: 6),
            Flexible(
              child: AnimatedLinkLabel(
                'Edit artwork',
                active: _artworkHovered && widget.enabled,
                pop: true,
              ),
            ),
          ],
        ),
      ],
    ),
  );
}
