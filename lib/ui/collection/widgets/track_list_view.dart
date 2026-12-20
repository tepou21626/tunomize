import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/core/song_row_content.dart';
import 'dart:async';
import 'package:tunomize/ui/core/indexed_scroll.dart';
import 'package:tunomize/ui/core/track_artwork_widget.dart';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'package:tunomize/ui/core/track_list_item_widget.dart';

class TrackListView extends StatefulWidget {
  const TrackListView({super.key, this.source});
  final List<Track>? source;

  static const listPadding = EdgeInsets.fromLTRB(16, 12, 16, 24);

  @override
  State<TrackListView> createState() => _TrackListViewState();
}

class _TrackListViewState extends State<TrackListView> {
  Timer? _settle;

  bool _onScroll(ScrollUpdateNotification update) {
    if (update.depth != 0) return false;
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
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Consumer<CollectionViewModel>(
      builder: (context, viewModel, build) {
        final tracks = widget.source ?? viewModel.tracks;
        if (tracks.isEmpty) {
          return Center(
            child: Padding(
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
                ],
              ),
            ),
          );
        }
        final scale = MediaQuery.textScalerOf(context);
        final extraHeight = (scale.scale(16) + scale.scale(14) - 30).clamp(
          0.0,
          double.infinity,
        );
        return NotificationListener<ScrollUpdateNotification>(
          onNotification: _onScroll,
          child: IndexedScroll(
            count: tracks.length,
            extent: 92 + extraHeight * 1.6,
            label: (i) => titleInitial(tracks[i].title),
            builder: (controller) => ListView.builder(
              controller: controller,
              // Let the sliver calculate the destination without laying out skipped rows.
              itemExtent: 92 + extraHeight * 1.6,
              padding: TrackListView.listPadding,
              physics: const AlwaysScrollableScrollPhysics(),
              itemCount: tracks.length,
              itemBuilder: (context, index) {
                if (_settle == null) {
                  return TrackListItemWidget(
                    trackIndex: index,
                    source: widget.source,
                  );
                }
                return SongRowContent(
                  preview: true,
                  track: tracks[index],
                  leading: SizedBox.square(
                    dimension: 68,
                    child: TrackArtworkPlaceholder(colorIndex: index),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}
