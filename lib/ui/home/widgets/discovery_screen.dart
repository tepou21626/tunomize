import 'package:tunomize/ui/core/current_track_highlight.dart';
import 'package:tunomize/ui/core/section_reveal.dart';
import 'package:tunomize/ui/core/track_artwork_widget.dart';
import 'package:tunomize/ui/core/library_panel.dart';
import 'package:tunomize/ui/core/library_page.dart';
import 'package:provider/provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tunomize/data/repositories/playback_repository.dart';
import 'package:tunomize/data/services/database_service.dart';
import 'package:tunomize/domain/discovery.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/playlists/playlist_view_model.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';

import 'package:tunomize/data/services/options.dart';
import 'package:tunomize/ui/core/playback_motion.dart';

class DiscoveryScreen extends StatefulWidget {
  const DiscoveryScreen({super.key});
  @override
  State<DiscoveryScreen> createState() => _DiscoveryState();
}

class _DiscoveryState extends State<DiscoveryScreen> {
  late final history = context.read<DatabaseService>().playEvents();
  String? selected;
  late Track? seed = context.read<PlaybackRepository>().currentTrack.value;
  Map<String, List<Track>>? mixes;
  @override
  Widget build(BuildContext context) {
    final library = context.read<CollectionViewModel>();
    return LibraryPage(
      icon: Icons.explore_rounded,
      title: 'Discover',
      actions: [
        IconButton(
          tooltip: 'New picks',
          icon: const Icon(Icons.refresh),
          onPressed: () => setState(() {
            mixes = null;
            selected = null;
            seed = context.read<PlaybackRepository>().currentTrack.value;
          }),
        ),
      ],
      body: FutureBuilder(
        future: history,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: Text('Could not read listening history.'),
            );
          }
          if (!snapshot.hasData) {
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (final height in [164.0, 80.0, 80.0, 80.0])
                  Container(
                    height: height,
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
              ],
            );
          }
          final lists = mixes ??= discoveryMixes(
            library.tracks,
            snapshot.requireData,
            context.read<PlaylistViewModel>().isLiked,
            seed: seed,
          );
          final entries = lists.entries
              .where((e) => e.value.isNotEmpty)
              .toList();
          final colors = Theme.of(context).colorScheme;
          final text = Theme.of(context).textTheme;
          final byPath = {for (final t in library.tracks) t.path: t};
          final recent = Option.private.enabled
              ? <Track>[]
              : context
                    .read<PlaybackRepository>()
                    .recentlyPlayed
                    .map((p) => byPath[p])
                    .whereType<Track>()
                    .take(12)
                    .toList();
          Widget rows(List<Track> tracks) => LibraryPanel(
            child: Column(
              children: [
                for (final (i, t) in tracks.indexed)
                  CurrentTrackHighlight(
                    track: t,
                    child: ListTile(
                      leading: TrackArtworkWidget(track: t, colorIndex: i),
                      title: Text(
                        t.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        t.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => library.selectTrack(i, source: tracks),
                    ),
                  ),
              ],
            ),
          );
          Widget card(
            MapEntry<String, List<Track>> entry, {
            bool featured = false,
          }) {
            final name = entry.key;
            final songs = entry.value;
            final active = selected == name;
            final description = switch (name) {
              'Song radio' => 'Based on ${seed!.title}',
              'Deep cuts' => 'Rarely played songs by artists you like',
              'Time machine' => 'Played this month last year',
              'Forgotten favorites' =>
                'Liked songs last played over three months ago',
              'Album roulette' || 'Finish the album' =>
                '${songs.first.album} · ${songs.first.artist}',
              _ => songs.length == 1 ? '1 song' : '${songs.length} songs',
            };
            void play() => library.selectTrack(0, source: songs);
            return Material(
              clipBehavior: Clip.antiAlias,
              borderRadius: BorderRadius.circular(22),
              color: colors.surfaceContainerLow,
              child: Ink(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: active || featured
                        ? [colors.primaryContainer, colors.secondaryContainer]
                        : [
                            colors.surfaceContainerLow,
                            colors.surfaceContainerHigh,
                          ],
                  ),
                ),
                child: InkWell(
                  onTap: () => setState(() => selected = active ? null : name),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        _MixCover(songs, featured ? 88 : 60),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                style:
                                    (featured
                                            ? text.titleLarge
                                            : text.titleMedium)
                                        ?.copyWith(fontWeight: FontWeight.bold),
                              ),
                              Text(
                                description,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: text.bodySmall,
                              ),
                              if (featured) ...[
                                const SizedBox(height: 10),
                                FilledButton.icon(
                                  onPressed: play,
                                  icon: const Icon(Icons.play_arrow_rounded),
                                  label: const Text('Play mix'),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (!featured)
                          IconButton.filledTonal(
                            tooltip: 'Play $name',
                            onPressed: play,
                            icon: const Icon(Icons.play_arrow_rounded),
                          ),
                        Icon(
                          active ? Icons.expand_less : Icons.expand_more,
                          size: 18,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }

          Widget expanded(String name) => AnimatedSize(
            duration: motionDuration(context, 220),
            alignment: Alignment.topCenter,
            child: selected == name
                ? rows(lists[name]!)
                : const SizedBox.shrink(),
          );
          return SectionReveal.list(
            padding: const EdgeInsets.all(16),
            children: [
              if (entries.isNotEmpty) ...[
                card(entries.first, featured: true),
                expanded(entries.first.key),
              ],
              if (entries.length > 1) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text('Made for you', style: text.titleLarge),
                ),
                LayoutBuilder(
                  builder: (_, box) {
                    final columns = (box.maxWidth / 340).floor().clamp(1, 3);
                    return Column(
                      children: [
                        for (var i = 1; i < entries.length; i += columns) ...[
                          Row(
                            children: [
                              for (var j = i; j < i + columns; j++)
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.all(4),
                                    child: j < entries.length
                                        ? card(entries[j])
                                        : const SizedBox.shrink(),
                                  ),
                                ),
                            ],
                          ),
                          for (final entry in entries.skip(i).take(columns))
                            expanded(entry.key),
                        ],
                      ],
                    );
                  },
                ),
              ],
              if (recent.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text('Recently played', style: text.titleLarge),
                ),
                rows(recent),
              ],
              const SizedBox(height: 12),
              if (seed == null || lists['Time machine']!.isEmpty)
                LibraryPanel(
                  child: Column(
                    children: [
                      if (seed == null)
                        const ListTile(
                          leading: Icon(Icons.radio_rounded),
                          title: Text('Select a song to start song radio.'),
                        ),
                      if (lists['Time machine']!.isEmpty)
                        const ListTile(
                          leading: Icon(Icons.history),
                          title: Text(
                            'Time machine will appear when you have listening history from this month last year.',
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _MixCover extends StatelessWidget {
  const _MixCover(this.tracks, this.size);
  final List<Track> tracks;
  final double size;
  @override
  Widget build(BuildContext context) {
    final albums = <(String, String?), Track>{};
    for (final t in tracks) {
      albums.putIfAbsent((t.artist, t.album ?? t.path), () => t);
      if (albums.length == 4) break;
    }
    final covers = albums.values.toList();
    if (covers.length == 1) {
      return TrackArtworkWidget(track: covers.first, colorIndex: 0, size: size);
    }
    return SizedBox.square(
      dimension: size,
      child: Wrap(
        children: [
          for (var i = 0; i < 4; i++)
            TrackArtworkWidget(
              track: covers[i % covers.length],
              colorIndex: i,
              size: size / 2,
            ),
        ],
      ),
    );
  }
}
