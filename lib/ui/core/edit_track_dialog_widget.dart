import 'package:tunomize/ui/core/overflow_label.dart';
import 'dart:io';
import 'artwork_editor.dart';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'package:tunomize/ui/core/track_info_widget.dart';

class EditTrackDialogWidget extends StatefulWidget {
  const EditTrackDialogWidget({
    super.key,
    required this.track,
    this.writeLibraryDetails = false,
  });

  final bool writeLibraryDetails;

  final Track track;

  @override
  State<EditTrackDialogWidget> createState() => _EditTrackDialogWidgetState();
}

class _EditTrackDialogWidgetState extends State<EditTrackDialogWidget> {
  var _formKey = GlobalKey<FormState>();
  final _history = <Track>[];
  int _cursor = 0;
  bool _scheduled = false;
  void _remember() {
    if (_scheduled) return;
    _scheduled = true;
    Future.microtask(() {
      _scheduled = false;
      if (!mounted) return;
      final last = _history[_cursor];
      if (last.title == _draft.title &&
          last.artist == _draft.artist &&
          last.album == _draft.album &&
          last.year == _draft.year &&
          last.trackNumber == _draft.trackNumber &&
          last.discNumber == _draft.discNumber &&
          listEquals(last.genres, _draft.genres) &&
          listEquals(last.tags, _draft.tags)) {
        return;
      }
      setState(() {
        _history.removeRange(_cursor + 1, _history.length);
        _history.add(_draft.clone());
        if (_history.length > 100) _history.removeAt(0);
        _cursor = _history.length - 1;
      });
    });
  }

  void _restore(int index) {
    FocusScope.of(context).unfocus();
    setState(() {
      _cursor = index;
      _draft.copyFrom(_history[index].clone());
      _formKey = GlobalKey<FormState>();
      _saveError = null;
    });
  }

  late final Track _draft;
  bool _isSaving = false;
  String? _saveError;
  bool _formEdited = false;
  bool _offerLibrarySave = false;
  Uint8List? _image;
  late final Future<Uint8List?> _original = context
      .read<CollectionViewModel>()
      .loadEditorArtwork(widget.track);
  late final _genres = {
    for (final t in context.read<CollectionViewModel>().tracks)
      for (final g in t.genres ?? <String>[])
        if (g.trim().isNotEmpty) g.trim().toLowerCase(): g.trim(),
  }.values.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

  late final _tags = {
    for (final t in context.read<CollectionViewModel>().tracks)
      for (final g in t.tags)
        if (g.trim().isNotEmpty) g.trim().toLowerCase(): g.trim(),
  }.values.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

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
    _history.add(_draft.clone());
  }

  Future<void> _save(
    CollectionViewModel viewModel, {
    bool libraryOnly = false,
  }) async {
    if (_isSaving) return;
    final image = _image;
    final coverOnly =
        image != null && !_formEdited && !widget.writeLibraryDetails;
    if (!coverOnly) {
      final invalid = _formKey.currentState!.validateGranularly();
      if (invalid.isNotEmpty) {
        final field = invalid.first;
        setState(
          () => _saveError = field.errorText ?? 'Check the highlighted field.',
        );
        await Scrollable.ensureVisible(field.context, alignment: .4);
        return;
      }
    }
    setState(() {
      _isSaving = true;
      _saveError = null;
      _offerLibrarySave = false;
    });
    var saved = false;
    var writingCover = coverOnly && !libraryOnly;
    var message = writingCover
        ? 'Could not embed the picture in this MP3. You can save it in Tunomize only.'
        : 'Could not save all track changes.';
    try {
      final original = widget.track;
      if (coverOnly) {
        if (libraryOnly || await viewModel.writeFrontCover(original, image)) {
          writingCover = false;
          message = 'Could not save the picture to the library.';
          await viewModel.saveArtwork(original, image);
          saved = true;
        }
      } else {
        final changed =
            widget.writeLibraryDetails ||
            original.title != _draft.title ||
            original.artist != _draft.artist ||
            original.year?.year != _draft.year?.year ||
            original.album != _draft.album ||
            original.trackNumber != _draft.trackNumber ||
            original.discNumber != _draft.discNumber ||
            !listEquals(original.genres, _draft.genres);
        if (changed && !original.path.toLowerCase().endsWith('.mp3')) {
          message =
              'Only MP3 files support embedded metadata edits. You can still change library tags.';
        } else {
          saved = (!changed && _image == null)
              ? (listEquals(original.tags, _draft.tags) ||
                    await viewModel.editTags(original, _draft.tags))
              : await viewModel.editTrack(original, _draft, artwork: _image);
        }
        if (saved && _image != null) {
          await viewModel.saveArtwork(original, _image!);
        }
      }
    } catch (error) {
      debugPrint('Could not save track changes: $error');
      if (error is FileSystemException && error.osError?.errorCode == 32) {
        message = 'The file is in use. Switch to another song and try again.';
      } else if (error is FileSystemException &&
          [1, 5, 13].contains(error.osError?.errorCode)) {
        message =
            'Write access required. Allow editing this audio file and try again.';
      }
      saved = false;
    }
    if (!mounted) return;
    if (saved) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _isSaving = false;
        _offerLibrarySave = writingCover;
        _saveError = message;
      });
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
                color: colors.primary,
                child: Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: colors.onPrimary.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: Icon(
                        Icons.edit_note_rounded,
                        color: colors.onPrimary,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Track details',
                            style: TextStyle(
                              color: colors.onPrimary,
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 3),
                          OverflowLabel(
                            widget.track.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: colors.onPrimary.withValues(alpha: 0.8),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: _isSaving
                          ? null
                          : () => Navigator.pop(context),
                      icon: Icon(Icons.close_rounded, color: colors.onPrimary),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(22, 22, 22, 12),
                  child: Column(
                    children: [
                      if (widget.writeLibraryDetails)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 12),
                          child: Text(
                            'This MP3 lacks a title or artist tag. Review the library values below. Saving writes all displayed metadata fields to the MP3.',
                          ),
                        ),
                      ArtworkEditor(
                        search: (service) => service.cover(
                          album: _draft.album,
                          title: _draft.title,
                          artist: _draft.artist,
                        ),
                        relatedTracks: [widget.track],
                        enabled: !_isSaving,
                        original: _original,
                        image: _image,
                        onChanged: (image) => setState(() {
                          _image = image;
                          _offerLibrarySave = false;
                          _saveError = null;
                        }),
                      ),
                      const SizedBox(height: 12),
                      if (_history.length > 1)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            IconButton(
                              tooltip: 'Undo metadata edit',
                              onPressed: _isSaving || _cursor == 0
                                  ? null
                                  : () => _restore(_cursor - 1),
                              icon: const Icon(Icons.undo),
                            ),
                            IconButton(
                              tooltip: 'Redo metadata edit',
                              onPressed:
                                  _isSaving || _cursor == _history.length - 1
                                  ? null
                                  : () => _restore(_cursor + 1),
                              icon: const Icon(Icons.redo),
                            ),
                          ],
                        ),
                      TrackInfoWidget(
                        key: ObjectKey(_formKey),
                        genreSuggestions: _genres,
                        tagSuggestions: _tags,
                        track: _draft,
                        originalTrack: widget.track,
                        formKey: _formKey,
                        onFormChanged: () {
                          _remember();
                          _formEdited = true;
                          if (_offerLibrarySave) {
                            setState(() => _offerLibrarySave = false);
                          }
                        },
                        artistSuggestions: viewModel.artistNames,
                        albumSuggestions: viewModel.albumNames,
                        albumByName: _isSaving ? null : viewModel.albumByName,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        widget.track.path.toLowerCase().endsWith('.mp3')
                            ? 'Tags and cover artwork are saved to the MP3 file.'
                            : 'Embedded details are read-only for this format. Library tags can still be edited.',
                        style: const TextStyle(fontSize: 12),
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
              if (_saveError != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                  child: Text(
                    _saveError!,
                    style: TextStyle(color: colors.error),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 10, 22, 20),
                child: OverflowBar(
                  alignment: MainAxisAlignment.end,
                  overflowAlignment: OverflowBarAlignment.end,
                  children: [
                    if (_offerLibrarySave)
                      TextButton(
                        onPressed: () => _save(viewModel, libraryOnly: true),
                        child: const Text('Save in Tunomize only'),
                      ),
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
