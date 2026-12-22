import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/playlist.dart';
import 'package:tunomize/domain/models/smart_rule.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import '../playlist_view_model.dart';

Future<void> smartDialog(BuildContext context, [Playlist? editing]) =>
    showDialog<void>(context: context, builder: (_) => _Editor(editing));

class _Editor extends StatefulWidget {
  const _Editor(this.playlist);
  final Playlist? playlist;
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  late final initial = widget.playlist?.rule ?? const SmartRule();
  late String name = widget.playlist?.name ?? '',
      artist = initial.artist,
      genre = initial.genre,
      tag = initial.tag;
  late int? from = initial.fromYear,
      to = initial.toYear,
      min = initial.minPlays,
      max = initial.maxPlays;
  late bool liked = initial.liked;
  bool saving = false;
  String? error;
  @override
  Widget build(BuildContext context) {
    final vm = context.watch<PlaylistViewModel>();
    final songs = context.watch<CollectionViewModel>().tracks;
    final rule = SmartRule(
      artist: artist.trim(),
      genre: genre.trim(),
      tag: tag.trim(),
      fromYear: from,
      toYear: to,
      minPlays: min,
      maxPlays: max,
      liked: liked,
    );
    final count = songs
        .where((track) => rule.matches(track, vm.isLiked))
        .length;
    final invalid =
        (from ?? 1) < 1 ||
        (to ?? 1) < 1 ||
        (from != null && to != null && from! > to!) ||
        (min != null && max != null && min! > max!);
    Widget field(
      String label,
      String value,
      ValueChanged<String> update, {
      int? digits,
    }) => TextFormField(
      initialValue: value,
      decoration: InputDecoration(labelText: label),
      keyboardType: digits == null ? TextInputType.text : TextInputType.number,
      inputFormatters: digits == null
          ? null
          : [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(digits),
            ],
      onChanged: (text) => setState(() {
        update(text);
        error = null;
      }),
    );
    Widget number(
      String label,
      int? value,
      ValueChanged<int?> update, {
      int digits = 4,
    }) => Expanded(
      child: field(
        label,
        value?.toString() ?? '',
        (text) => update(int.tryParse(text)),
        digits: digits,
      ),
    );
    return AlertDialog(
      title: Text(
        widget.playlist == null ? 'New smart playlist' : 'Edit smart playlist',
      ),
      scrollable: true,
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            field('Playlist name', name, (v) => name = v),
            const SizedBox(height: 16),
            const Text(
              'Songs must match all rules. Leave a field blank to include any value.',
            ),
            field('Artist contains', artist, (v) => artist = v),
            field('Genre', genre, (v) => genre = v),
            Row(
              children: [
                number('From year', from, (v) => from = v),
                const SizedBox(width: 12),
                number('To year', to, (v) => to = v),
              ],
            ),
            Row(
              children: [
                number('Min plays', min, (v) => min = v, digits: 8),
                const SizedBox(width: 12),
                number('Max plays', max, (v) => max = v, digits: 8),
              ],
            ),
            field('Tag', tag, (v) => tag = v),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Liked songs only'),
              value: liked,
              onChanged: (v) => setState(() => liked = v),
            ),
            Text(
              invalid
                  ? 'Check the year and play count ranges.'
                  : error ?? '$count matching ${count == 1 ? "song" : "songs"}',
              style: TextStyle(
                color: invalid || error != null
                    ? Theme.of(context).colorScheme.error
                    : Theme.of(context).colorScheme.primary,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: invalid || name.trim().isEmpty || saving
              ? null
              : () async {
                  setState(() => saving = true);
                  try {
                    await vm.saveSmart(name, rule, editing: widget.playlist);
                    if (context.mounted) Navigator.pop(context);
                  } catch (e) {
                    if (mounted) {
                      setState(() {
                        saving = false;
                        error = e is StateError
                            ? e.message
                            : 'Unable to save playlist. Try another name.';
                      });
                    }
                  }
                },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
