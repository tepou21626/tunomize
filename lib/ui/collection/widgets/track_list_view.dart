import 'package:tunomize/ui/core/section_reveal.dart';
import 'package:tunomize/ui/core/ui_metrics.dart';
import 'package:tunomize/ui/core/track_selection.dart';
import 'package:tunomize/ui/core/track_sort.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/core/song_row_content.dart';
import 'dart:async';
import 'package:tunomize/ui/settings/settings_view_model.dart';
import 'package:tunomize/ui/settings/widgets/settings_screen.dart';
import 'package:tunomize/ui/core/playback_motion.dart';
import 'package:tunomize/ui/core/indexed_scroll.dart';
import 'package:tunomize/ui/core/track_artwork_widget.dart';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'package:tunomize/ui/core/track_list_item_widget.dart';

class FloatingLibraryActions extends StatelessWidget {
  const FloatingLibraryActions({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => PositionedDirectional(
    end: 24,
    bottom: 16,
    child: SafeArea(
      top: false,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: children,
      ),
    ),
  );
}

class TrackListView extends StatefulWidget {
  const TrackListView({super.key, this.source});
  final List<Track>? source;

  static const listPadding = EdgeInsets.fromLTRB(16, 12, 16, 96);

  @override
  State<TrackListView> createState() => _TrackListViewState();
}

class _TrackListViewState extends State<TrackListView> {
  Timer? _settle;
  String _query = '';
  bool _searching = false;
  bool _collapsed = false;
  String _scope = 'All';
  double _reverseDistance = 0;
  bool _matches(Track track) {
    bool matches(String? text) => text?.toLowerCase().contains(_query) ?? false;
    return (_scope == 'All' || _scope == 'Title') && matches(track.title) ||
        (_scope == 'All' || _scope == 'Artist') && matches(track.artist) ||
        (_scope == 'All' || _scope == 'Album') && matches(track.album) ||
        (_scope == 'All' || _scope == 'Genre') &&
            (track.genres?.any(matches) ?? false) ||
        (_scope == 'All' || _scope == 'Tags') && track.tags.any(matches);
  }

  PlaylistSort _sort = PlaylistSort.title;
  List<Track>? _input, _ordered;
  List<Track> _songs(List<Track> input) {
    if (_sort == PlaylistSort.title) return input;
    if (!identical(input, _input) || _ordered == null) {
      _input = input;
      _ordered = sortedPlaylist(input, _sort);
    }
    return _ordered!;
  }

  bool _onScroll(ScrollUpdateNotification update) {
    if (update.depth != 0) return false;
    if (widget.source == null && !_searching) {
      final delta = update.scrollDelta ?? 0;
      _reverseDistance = delta > 0 ? 0 : _reverseDistance - delta;
      final hide =
          update.metrics.pixels > 100 &&
          _reverseDistance < 24 &&
          update.metrics.maxScrollExtent > 180;
      if (_collapsed != hide && (delta > 0 || !hide)) {
        setState(() => _collapsed = hide);
      }
    }
    if (_settle == null &&
        (update.scrollDelta ?? 0).abs() <
            update.metrics.viewportDimension / 2) {
      return false;
    }
    // Newly built rows only need text while the thumb skips entire screens.
    _settle?.cancel();
    _settle = Timer(const Duration(milliseconds: 90), () {
      setState(() => _settle = null);
    });
    return false;
  }

  @override
  void dispose() {
    _settle?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      TrackSelection(child: _content(context));
  Widget _content(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Consumer<CollectionViewModel>(
      builder: (context, viewModel, build) {
        final all = widget.source ?? _songs(viewModel.tracks);
        if (all.isEmpty) {
          return Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 96,
                    height: 96,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: [
                          colors.primaryContainer,
                          colors.secondaryContainer,
                        ],
                      ),
                    ),
                    child: Icon(
                      Icons.music_note_rounded,
                      size: 44,
                      color: colors.primary,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'Your next favourite starts here',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Add music to your library to see it here.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: colors.onSurfaceVariant),
                  ),
                  if (widget.source == null &&
                      context.read<SettingsViewModel?>() != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: FilledButton.icon(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const SettingsScreen(),
                          ),
                        ),
                        icon: const Icon(Icons.create_new_folder_outlined),
                        label: const Text('Manage music directories'),
                      ),
                    ),
                ],
              ),
            ),
          );
        }
        final tracks = _query.isEmpty ? all : all.where(_matches).toList();
        final extent = UiMetrics.songExtent(context);
        final list = NotificationListener<ScrollUpdateNotification>(
          onNotification: _onScroll,
          child: IndexedScroll(
            key: PageStorageKey((_sort, _query.isEmpty)),
            alphabet: widget.source == null && _sort == PlaylistSort.title,
            count: tracks.length,
            extent: extent,
            label: (i) => switch (_sort) {
              PlaylistSort.year => tracks[i].year?.year.toString() ?? '\u2014',
              PlaylistSort.added => MaterialLocalizations.of(
                context,
              ).formatShortDate(tracks[i].addedAt),
              _ => titleInitial(tracks[i].title),
            },
            builder: (controller) => SectionReveal(
              builder: (reveal) => ListView.builder(
                controller: controller,
                // Let the sliver calculate the destination without laying out skipped rows.
                itemExtent: extent,
                padding: widget.source == null
                    ? const EdgeInsets.fromLTRB(16, 12, 16, 96)
                    : TrackListView.listPadding,
                physics: const AlwaysScrollableScrollPhysics(),
                itemCount: tracks.length,
                itemBuilder: (context, index) {
                  if (_settle == null) {
                    return reveal(
                      index,
                      TrackListItemWidget(
                        trackIndex: index,
                        source: tracks,
                        showYear: _sort == PlaylistSort.year,
                      ),
                    );
                  }
                  return reveal(
                    index,
                    SongRowContent(
                      preview: true,
                      showYear: _sort == PlaylistSort.year,
                      track: tracks[index],
                      leading: SizedBox.square(
                        dimension: UiMetrics.artwork,
                        child: TrackArtworkPlaceholder(colorIndex: index),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        );
        if (widget.source != null) return list;
        const labels = {
          PlaylistSort.title: 'Alphabetical',
          PlaylistSort.year: 'Year',
          PlaylistSort.added: 'Last added',
        };
        return Column(
          children: [
            AnimatedSize(
              duration: motionDuration(context, 180),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: _collapsed && tracks.length > 10
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          if (_searching)
                            Expanded(
                              child: TextField(
                                autofocus: true,
                                decoration: const InputDecoration(
                                  prefixIcon: Icon(Icons.search_rounded),
                                  hintText: 'Filter songs',
                                ),
                                onChanged: (v) => setState(
                                  () => _query = v.trim().toLowerCase(),
                                ),
                              ),
                            )
                          else
                            Expanded(
                              child: Text(
                                '${tracks.length} ${tracks.length == 1 ? 'song' : 'songs'}',
                              ),
                            ),
                          IconButton(
                            tooltip: _searching
                                ? 'Clear filter'
                                : 'Filter songs',
                            icon: Icon(
                              _searching
                                  ? Icons.close_rounded
                                  : Icons.search_rounded,
                            ),
                            onPressed: () => setState(() {
                              _query = '';
                              _scope = 'All';
                              _searching = !_searching;
                            }),
                          ),
                          TrackSortButton(
                            labels: labels,
                            sort: _sort,
                            tooltip: 'Sort songs',
                            onSelected: (value) => setState(() {
                              _sort = value;
                              _ordered = null;
                            }),
                          ),
                        ],
                      ),
                    ),
            ),
            if (_searching)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                child: Row(
                  spacing: 8,
                  children: [
                    for (final name in [
                      'All',
                      'Title',
                      'Artist',
                      'Album',
                      'Genre',
                      'Tags',
                    ])
                      ChoiceChip(
                        label: Text(name),
                        selected: _scope == name,
                        onSelected: (_) => setState(() => _scope = name),
                      ),
                  ],
                ),
              ),
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (tracks.isEmpty)
                    Center(
                      child: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.search_off_rounded, size: 40),
                            const Text('No matching songs'),
                            TextButton(
                              onPressed: () => setState(() {
                                _query = '';
                                _searching = false;
                              }),
                              child: const Text('Clear filter'),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    list,
                  if (tracks.isNotEmpty && !TrackSelection.active(context))
                    FloatingLibraryActions(
                      children: [
                        FloatingActionButton(
                          heroTag: null,
                          tooltip: 'Shuffle all songs',
                          onPressed: () =>
                              viewModel.playCollection(tracks, shuffled: true),
                          child: const Icon(Icons.shuffle_rounded),
                        ),
                        FloatingActionButton.extended(
                          heroTag: null,
                          tooltip: 'Play all songs',
                          onPressed: () =>
                              viewModel.playCollection(tracks, shuffled: false),
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: const Text('Play all'),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
