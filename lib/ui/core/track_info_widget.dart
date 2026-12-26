import 'package:tunomize/domain/library_health.dart';
import 'package:tunomize/ui/core/desktop_hover.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/domain/models/album.dart';

class TrackInfoWidget extends StatefulWidget {
  const TrackInfoWidget({
    super.key,
    required this.track,
    required this.originalTrack,
    required this.formKey,
    this.onFormChanged,
    required this.artistSuggestions,
    required this.albumSuggestions,
    this.albumByName,
    this.genreSuggestions = const [],
    this.tagSuggestions = const [],
  });

  final Track track;
  final Track originalTrack;
  final GlobalKey<FormState> formKey;
  final VoidCallback? onFormChanged;
  final List<String> artistSuggestions;
  final List<String> albumSuggestions, genreSuggestions, tagSuggestions;
  final Album? Function(String)? albumByName;

  @override
  State<TrackInfoWidget> createState() => _TrackInfoWidgetState();
}

class _TrackInfoWidgetState extends State<TrackInfoWidget> {
  late final TextEditingController _titleController;
  late final TextEditingController _yearController;
  late final TextEditingController _genresController;
  late final _tagsController = TextEditingController(
    text: widget.track.tags.join(', '),
  );
  final _tagScroll = ScrollController();
  final _scroll = ScrollController();
  int _swapRevision = 0;

  void _changeNames(void Function(Track) change) {
    FocusScope.of(context).unfocus();
    setState(() {
      change(widget.track);
      _titleController.text = widget.track.title;
      _swapRevision++;
    });
    widget.onFormChanged?.call();
  }

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.track.title);
    _yearController = TextEditingController(
      text: widget.track.year?.year.toString() ?? '',
    );
    _genresController = TextEditingController(
      text: widget.track.genres?.join(', ') ?? '',
    );
  }

  @override
  void dispose() {
    _titleController.dispose();
    _yearController.dispose();
    _genresController.dispose();
    _scroll.dispose();
    _tagsController.dispose();
    _tagScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final added = widget.track.addedAt.toLocal();
    final name = widget.track.album;
    final album = name == null ? null : widget.albumByName?.call(name);
    final date = MaterialLocalizations.of(context).formatShortDate(added);
    final time = TimeOfDay.fromDateTime(added).format(context);
    return Form(
      key: widget.formKey,
      onChanged: widget.onFormChanged,
      child: Column(
        children: [
          _field(
            controller: _titleController,
            label: 'Title',
            icon: Icons.music_note_rounded,
            isChanged: widget.track.title != widget.originalTrack.title,
            onChanged: (value) => setState(() {
              widget.track.title = value.trim();
            }),
            validator: (value) => value == null || value.trim().isEmpty
                ? 'Add a title for this track'
                : null,
          ),
          const SizedBox(height: 14),
          _artistField(),
          const SizedBox(height: 14),
          _albumField(),
          Builder(
            builder: (context) {
              final suggestion = suggestedSwap(widget.track);
              final names = suggestedNames(widget.track);
              return Wrap(
                alignment: WrapAlignment.center,
                children: [
                  if (names != null)
                    TextButton.icon(
                      onPressed: () => _changeNames((draft) {
                        draft.title = names.title;
                        draft.artist = names.artist;
                      }),
                      icon: const Icon(Icons.auto_fix_high),
                      label: Text(
                        "Fill from filename: ${names.artist} - ${names.title}",
                      ),
                    ),
                  if (suggestion != null)
                    TextButton.icon(
                      onPressed: () => _changeNames(suggestion.apply),
                      icon: const Icon(Icons.auto_fix_high),
                      label: Text("Filename suggests ${suggestion.label}"),
                    ),
                  PopupMenuButton<FieldSwap>(
                    tooltip: "Swap fields",
                    onSelected: (swap) => _changeNames(swap.apply),
                    itemBuilder: (_) => [
                      for (final swap in FieldSwap.values)
                        PopupMenuItem(value: swap, child: Text(swap.label)),
                    ],
                    child: const Padding(
                      padding: EdgeInsets.all(12),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.swap_horiz),
                          SizedBox(width: 6),
                          Text("Swap fields"),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _numberField(
                'Track #',
                Icons.tag,
                widget.originalTrack.trackNumber,
                widget.track.trackNumber,
                (n) => widget.track.trackNumber = n,
              ),
              const SizedBox(width: 12),
              _numberField(
                'Disc #',
                Icons.album_outlined,
                widget.originalTrack.discNumber,
                widget.track.discNumber,
                (n) => widget.track.discNumber = n,
              ),
            ],
          ),
          const SizedBox(height: 14),
          _field(
            controller: _yearController,
            label: 'Year',
            icon: Icons.calendar_month_rounded,
            isChanged:
                widget.track.year?.year != widget.originalTrack.year?.year,
            keyboardType: TextInputType.number,
            onChanged: (value) => setState(() {
              final year = int.tryParse(value.trim());
              widget.track.year = year == null ? null : DateTime(year);
            }),
            validator: (value) {
              if (value == null || value.trim().isEmpty) return null;
              final year = int.tryParse(value.trim());
              if (year == null || year < 1000 || year > 9999) {
                return 'Enter a year from 1000 to 9999';
              }
              return null;
            },
          ),
          const SizedBox(height: 14),
          ..._labels(album, tags: false),
          const SizedBox(height: 14),
          ..._labels(album, tags: true),
          const SizedBox(height: 10),
          _detail(
            Icons.schedule_rounded,
            'Duration  ${_formatDuration(widget.track.duration)}',
          ),
          const SizedBox(height: 9),
          _detail(Icons.playlist_add_rounded, 'Date added  $date · $time'),
        ],
      ),
    );
  }

  Widget _detail(IconData icon, String text) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      children: [
        Icon(icon, size: 17, color: color),
        const SizedBox(width: 9),
        Expanded(
          child: Text(text, style: TextStyle(color: color, fontSize: 13)),
        ),
      ],
    );
  }

  Widget _numberField(
    String label,
    IconData icon,
    int? original,
    int? value,
    ValueChanged<int?> update,
  ) {
    return Expanded(
      child: TextFormField(
        initialValue: value?.toString() ?? '',
        keyboardType: TextInputType.number,
        decoration: _decoration(label, icon, isChanged: original != value),
        onChanged: (text) =>
            setState(() => update(int.tryParse(text.trim(), radix: 10))),
        validator: (text) {
          final input = text?.trim() ?? '';
          if (input.isEmpty) return null;
          return (int.tryParse(input, radix: 10) ?? 0) > 0
              ? null
              : 'Use 1 or higher';
        },
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required ValueChanged<String> onChanged,
    bool isChanged = false,
    String? hint,
    TextInputType? keyboardType,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      onChanged: onChanged,
      validator: validator,
      decoration: _decoration(label, icon, isChanged: isChanged, hint: hint),
    );
  }

  Widget _artistField() => Autocomplete<String>(
    key: ValueKey(("artist", _swapRevision)),
    initialValue: TextEditingValue(text: widget.track.artist),
    optionsBuilder: (value) {
      final query = value.text.trim().toLowerCase();
      if (query.isEmpty) return const Iterable<String>.empty();
      return widget.artistSuggestions
          .where((name) => name.toLowerCase().contains(query))
          .where((name) => name.toLowerCase() != query)
          .take(8);
    },
    onSelected: (artist) => setState(() => widget.track.artist = artist),
    fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) =>
        TextFormField(
          controller: controller,
          focusNode: focusNode,
          textCapitalization: TextCapitalization.words,
          onFieldSubmitted: (_) => onFieldSubmitted(),
          onChanged: (value) =>
              setState(() => widget.track.artist = value.trim()),
          validator: (value) => value == null || value.trim().isEmpty
              ? 'Add an artist name'
              : null,
          decoration: _decoration(
            'Artist',
            Icons.person_rounded,
            isChanged: widget.track.artist != widget.originalTrack.artist,
          ),
        ),
    optionsViewBuilder: (context, onSelected, options) {
      final matches = options.toList();
      return Align(
        alignment: Alignment.topLeft,
        child: Material(
          elevation: 5,
          borderRadius: BorderRadius.circular(14),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 240, maxWidth: 420),
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 6),
              shrinkWrap: true,
              itemCount: matches.length,
              itemBuilder: (context, index) => ListTile(
                dense: true,
                leading: const Icon(Icons.person_outline_rounded),
                title: Text(matches[index]),
                onTap: () => onSelected(matches[index]),
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _albumField() => Autocomplete<String>(
    key: ValueKey(("album", _swapRevision)),
    initialValue: TextEditingValue(text: widget.track.album ?? ''),
    optionsBuilder: (value) {
      final query = value.text.trim().toLowerCase();
      if (query.isEmpty) return const Iterable<String>.empty();
      return widget.albumSuggestions
          .where((name) => name.toLowerCase().contains(query))
          .where((name) => name.toLowerCase() != query)
          .take(8);
    },
    onSelected: (album) => setState(() => widget.track.album = album),
    fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) =>
        TextFormField(
          controller: controller,
          focusNode: focusNode,
          textCapitalization: TextCapitalization.words,
          onFieldSubmitted: (_) => onFieldSubmitted(),
          onChanged: (value) => setState(() {
            widget.track.album = value.trim().isEmpty ? null : value.trim();
          }),
          decoration: _decoration(
            'Album',
            Icons.album_rounded,
            isChanged: widget.track.album != widget.originalTrack.album,
          ),
        ),
    optionsViewBuilder: (context, onSelected, options) {
      final matches = options.toList();
      return Align(
        alignment: Alignment.topLeft,
        child: Material(
          elevation: 5,
          borderRadius: BorderRadius.circular(14),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 240, maxWidth: 420),
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 6),
              shrinkWrap: true,
              itemCount: matches.length,
              itemBuilder: (context, index) => ListTile(
                dense: true,
                leading: const Icon(Icons.album_outlined),
                title: Text(matches[index]),
                onTap: () => onSelected(matches[index]),
              ),
            ),
          ),
        ),
      );
    },
  );

  InputDecoration _decoration(
    String label,
    IconData icon, {
    bool isChanged = false,
    String? hint,
  }) {
    final colors = Theme.of(context).colorScheme;
    return InputDecoration(
      labelText: isChanged ? '$label *' : label,
      hintText: hint,
      prefixIcon: Icon(icon, size: 20),
      filled: true,
      fillColor: colors.surfaceContainerHighest,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: BorderSide(color: colors.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: BorderSide(color: colors.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: BorderSide(color: colors.primary, width: 1.5),
      ),
    );
  }

  String _formatDuration(Duration duration) =>
      '${duration.inMinutes}:${(duration.inSeconds % 60).toString().padLeft(2, '0')}';

  List<Widget> _labels(Album? album, {required bool tags}) {
    final controller = tags ? _tagsController : _genresController;
    final scroll = tags ? _tagScroll : _scroll;
    final suggestions = tags ? widget.tagSuggestions : widget.genreSuggestions;
    final current = tags ? widget.track.tags : widget.track.genres;
    void setValues(List<String> values) {
      if (tags) {
        widget.track.tags = values;
      } else {
        widget.track.genres = values.isEmpty ? null : values;
      }
    }

    final existing = {
      for (final g in current ?? const <String>[]) g.trim().toLowerCase(),
    };
    final missing = [
      for (final genre
          in (tags ? album?.tags : album?.genres) ?? const <String>[])
        if (!existing.contains(genre.toLowerCase())) genre,
    ];
    return [
      _field(
        controller: controller,
        label: tags ? 'Tags' : 'Genres',
        hint: tags
            ? 'Library only. Separate tags with commas'
            : 'Separate genres with commas',
        icon: tags ? Icons.label_rounded : Icons.local_offer_rounded,
        isChanged: !_sameGenres(
          current,
          tags ? widget.originalTrack.tags : widget.originalTrack.genres,
        ),
        onChanged: (value) => setState(() {
          setValues(
            tags
                ? Track.parseTags(value)
                : value
                      .split(',')
                      .map((s) => s.trim())
                      .where((s) => s.isNotEmpty)
                      .toList(),
          );
        }),
      ),
      const SizedBox(height: 14),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          icon: const Icon(Icons.album_outlined),
          label: Text(
            tags ? 'Inherit tags from album' : 'Inherit genres from album',
          ),
          onPressed: missing.isEmpty
              ? null
              : () => setState(() {
                  final genres = [...?current, ...missing];
                  setValues(genres);
                  controller.text = genres.join(', ');
                }),
        ),
      ),
      if (suggestions.isNotEmpty)
        ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: tags ? 120 : 0,
            maxHeight: 120,
          ),
          child: Scrollbar(
            controller: scroll,
            child: SingleChildScrollView(
              controller: scroll,
              primary: false,
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final genre in suggestions)
                    FilterChip(
                      mouseCursor: windowsClickCursor,
                      label: Text(genre),
                      selected:
                          current?.any(
                            (g) => g.toLowerCase() == genre.toLowerCase(),
                          ) ??
                          false,
                      onSelected: (selected) => setState(() {
                        final values = [...?current]
                          ..removeWhere(
                            (g) => g.toLowerCase() == genre.toLowerCase(),
                          );
                        if (selected) values.add(genre);
                        setValues(values);
                        controller.text = values.join(', ');
                      }),
                    ),
                ],
              ),
            ),
          ),
        ),
    ];
  }

  bool _sameGenres(List<String>? left, List<String>? right) {
    if (identical(left, right)) return true;
    if (left == null || right == null || left.length != right.length) {
      return false;
    }
    for (var index = 0; index < left.length; index++) {
      if (left[index] != right[index]) return false;
    }
    return true;
  }
}
