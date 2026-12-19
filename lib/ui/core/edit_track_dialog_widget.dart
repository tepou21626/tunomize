import 'player_hover.dart';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'artwork_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'package:tunomize/ui/core/track_info_widget.dart';

class EditTrackDialogWidget extends StatefulWidget {
  const EditTrackDialogWidget({super.key, required this.track});

  final Track track;

  @override
  State<EditTrackDialogWidget> createState() => _EditTrackDialogWidgetState();
}

class _EditTrackDialogWidgetState extends State<EditTrackDialogWidget> {
  final _formKey = GlobalKey<FormState>();
  late final Track _draft;
  bool _isSaving = false;
  bool _artworkHovered = false;
  Uint8List? _image;
  late final Future<Uint8List?> _original = context
      .read<CollectionViewModel>()
      .loadTrackArtwork(widget.track);
  late final _genres = {
    for (final t in context.read<CollectionViewModel>().tracks)
      for (final g in t.genres ?? <String>[])
        if (g.trim().isNotEmpty) g.trim().toLowerCase(): g.trim(),
  }.values.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

  Future<void> _pick() async {
    final fromFile = await showDialog<bool>(
      context: context,
      builder: (c) => SimpleDialog(
        title: const Text('Edit artwork'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('From file'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('From existing artwork'),
          ),
        ],
      ),
    );
    if (fromFile == null || !mounted) return;
    try {
      final bytes = fromFile
          ? await (await FilePicker.pickFile(
              type: FileType.image,
            ))?.readAsBytes()
          : await showDialog<Uint8List>(
              context: context,
              builder: (_) => const ArtworkPicker(),
            );
      if (bytes == null || !mounted) return;
      if (bytes.length > 8 * 1024 * 1024) throw const FormatException();
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: 96);
      try {
        (await codec.getNextFrame()).image.dispose();
      } finally {
        codec.dispose();
      }
      if (mounted) setState(() => _image = bytes);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Choose a readable image up to 8 MB.')),
      );
    }
  }

  Future<void> _delete(CollectionViewModel model) async {
    final ok = await confirmFileDeletion(context, widget.track);
    if (ok != true || !mounted) return;
    setState(() => _isSaving = true);
    try {
      final removed = await model.deleteFile(widget.track);
      if (removed && mounted) Navigator.pop(context);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Could not complete deletion. Check file permissions and rescan your library.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _draft = widget.track.clone();
  }

  Future<void> _save(CollectionViewModel viewModel) async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);
    var saved = false;
    try {
      final original = widget.track;
      final changed =
          original.title != _draft.title ||
          original.artist != _draft.artist ||
          original.year?.year != _draft.year?.year ||
          original.album != _draft.album ||
          !listEquals(original.genres, _draft.genres);
      saved = !changed || await viewModel.editTrack(original, _draft);
      if (saved && _image != null) {
        await viewModel.saveArtwork(original, _image!);
      }
    } catch (_) {
      saved = false;
    }
    if (!mounted) return;
    setState(() => _isSaving = false);
    if (saved) {
      Navigator.of(context).pop(true);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save all track changes.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Consumer<CollectionViewModel>(
      builder: (context, viewModel, _) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 540,
            maxHeight: MediaQuery.sizeOf(context).height * 0.88,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(22, 20, 14, 20),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFF7156E8), Color(0xFFA36CDE)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: const Icon(
                        Icons.edit_note_rounded,
                        color: Colors.white,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Track details',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            widget.track.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white70),
                          ),
                        ],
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
                  padding: const EdgeInsets.fromLTRB(22, 22, 22, 12),
                  child: Column(
                    children: [
                      TextButton(
                        onHover: (value) =>
                            setState(() => _artworkHovered = value),
                        style: TextButton.styleFrom(
                          overlayColor: Colors.transparent,
                          foregroundColor: Theme.of(
                            context,
                          ).colorScheme.onSurfaceVariant,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ).copyWith(foregroundBuilder: (_, _, child) => child!),
                        onPressed: _isSaving ? null : _pick,
                        child: Column(
                          children: [
                            CoverPop(
                              hovered: _artworkHovered && !_isSaving,
                              child: SizedBox.square(
                                dimension: 124,
                                child: FutureBuilder<Uint8List?>(
                                  future: _original,
                                  builder: (_, snap) {
                                    final bytes = _image ?? snap.data;
                                    const placeholder = Icon(
                                      Icons.album_rounded,
                                      size: 84,
                                    );
                                    return bytes == null
                                        ? placeholder
                                        : Image.memory(
                                            bytes,
                                            cacheWidth: 360,
                                            fit: BoxFit.contain,
                                            errorBuilder: (_, _, _) =>
                                                placeholder,
                                          );
                                  },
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
                                    active: _artworkHovered && !_isSaving,
                                    pop: true,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      TrackInfoWidget(
                        genreSuggestions: _genres,
                        track: _draft,
                        originalTrack: widget.track,
                        formKey: _formKey,
                        artistSuggestions: viewModel.artistNames,
                        albumSuggestions: viewModel.albumNames,
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Tags are saved to the audio file. Artwork is saved in Tunomize.',
                        style: TextStyle(fontSize: 12),
                      ),
                      TextButton.icon(
                        onPressed: _isSaving ? null : () => _delete(viewModel),
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('Delete file'),
                        style: TextButton.styleFrom(
                          foregroundColor: colors.error,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 10, 22, 20),
                child: OverflowBar(
                  alignment: MainAxisAlignment.end,
                  overflowAlignment: OverflowBarAlignment.end,
                  children: [
                    TextButton(
                      onPressed: _isSaving
                          ? null
                          : () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: _isSaving ? null : () => _save(viewModel),
                      icon: _isSaving
                          ? const SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.check_rounded, size: 18),
                      label: const Text('Save changes'),
                      style: FilledButton.styleFrom(
                        backgroundColor: colors.primary,
                        foregroundColor: colors.onPrimary,
                      ),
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

Future<bool?> confirmFileDeletion(BuildContext context, Track track) {
  return showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Delete audio file?'),
      scrollable: true,
      content: Text(
        'Permanently delete this file from your device and remove it from all playlists? This cannot be undone.\n\n${track.path}',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(c).colorScheme.error,
          ),
          onPressed: () => Navigator.pop(c, true),
          child: const Text('Delete file'),
        ),
      ],
    ),
  );
}
