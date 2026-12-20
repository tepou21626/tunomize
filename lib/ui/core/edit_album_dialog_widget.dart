import 'dart:typed_data';

import 'artwork_editor.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/album.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';

class EditAlbumDialogWidget extends StatefulWidget {
  const EditAlbumDialogWidget({super.key, required this.album});

  final Album album;

  @override
  State<EditAlbumDialogWidget> createState() => _EditAlbumDialogWidgetState();
}

class _EditAlbumDialogWidgetState extends State<EditAlbumDialogWidget> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  Uint8List? _selectedImage;
  Uint8List? _cachedImage;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.album.name);
    if (widget.album.image == null && widget.album.songs.isNotEmpty) {
      context
          .read<CollectionViewModel>()
          .loadTrackArtwork(widget.album.songs.first)
          .then((image) {
            if (mounted && image != null) setState(() => _cachedImage = image);
          });
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _save(CollectionViewModel viewModel) async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);
    var saved = false;
    try {
      saved = await viewModel.editAlbum(
        album: widget.album,
        newName: _nameController.text.trim(),
        image: _selectedImage,
      );
    } catch (_) {
      saved = false;
    }
    if (!mounted) return;
    setState(() => _isSaving = false);
    if (saved) {
      Navigator.of(context).pop(true);
    } else {
      _showError(
        'Could not save album details. Check that the name is unique and the tracks are writable.',
      );
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final image = _selectedImage ?? widget.album.image ?? _cachedImage;
    return Consumer<CollectionViewModel>(
      builder: (context, viewModel, _) => Dialog(
        clipBehavior: Clip.antiAlias,
        insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 460,
            maxHeight: MediaQuery.sizeOf(context).height * 0.86,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(22, 18, 14, 18),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFF7156E8), Color(0xFFA36CDE)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.album_rounded,
                      color: Colors.white,
                      size: 28,
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'Album details',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: _isSaving
                          ? null
                          : () => Navigator.pop(context),
                      icon: const Icon(
                        Icons.close_rounded,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(22),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      children: [
                        ArtworkEditor(
                          search: (service) => service.cover(
                            album: _nameController.text,
                            artist: widget.album.songs
                                .map((song) => song.artist)
                                .toSet()
                                .singleOrNull,
                          ),
                          relatedTracks: widget.album.songs,
                          enabled: !_isSaving,
                          image: image,
                          placeholder: _AlbumImagePlaceholder(
                            name: widget.album.name,
                          ),
                          onChanged: (bytes) =>
                              setState(() => _selectedImage = bytes),
                        ),
                        const SizedBox(height: 20),
                        TextFormField(
                          controller: _nameController,
                          enabled: !_isSaving,
                          textCapitalization: TextCapitalization.words,
                          validator: (value) =>
                              value == null || value.trim().isEmpty
                              ? 'Add an album name'
                              : null,
                          decoration: InputDecoration(
                            labelText: 'Album name',
                            prefixIcon: const Icon(Icons.album_outlined),
                            filled: true,
                            fillColor: colors.surfaceContainerHighest,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(15),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 8, 22, 20),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Renaming updates every track in this album.',
                        style: TextStyle(
                          color: colors.onSurfaceVariant,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _isSaving
                          ? null
                          : () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: _isSaving ? null : () => _save(viewModel),
                      child: _isSaving
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Save'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AlbumImagePlaceholder extends StatelessWidget {
  const _AlbumImagePlaceholder({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [colors.primaryContainer, colors.tertiaryContainer],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Center(
            child: Icon(
              Icons.album_rounded,
              size: 58,
              color: colors.onPrimaryContainer,
            ),
          ),
          Positioned(
            left: 12,
            bottom: 10,
            child: Text(
              name.isEmpty ? '?' : name[0].toUpperCase(),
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
}
