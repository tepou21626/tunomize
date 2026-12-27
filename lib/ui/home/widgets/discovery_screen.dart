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

class DiscoveryScreen extends StatefulWidget {
  const DiscoveryScreen({super.key});
  @override
  State<DiscoveryScreen> createState() => _DiscoveryState();
}

class _DiscoveryState extends State<DiscoveryScreen> {
  late final history = context.read<DatabaseService>().playEvents();
  late final seed = context.read<PlaybackRepository>().currentTrack.value;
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
          onPressed: () => setState(() => mixes = null),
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
            return const Center(child: CircularProgressIndicator());
          }
          final lists = mixes ??= discoveryMixes(
            library.tracks,
            snapshot.requireData,
            context.read<PlaylistViewModel>().isLiked,
            seed: seed,
          );
          return SectionReveal.list(
            padding: const EdgeInsets.all(16),
            children: [
              for (final entry in lists.entries)
                if (entry.value.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: LibraryPanel(
                      child: ExpansionTile(
                        key: PageStorageKey(entry.key),
                        tilePadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        leading: IconButton.filled(
                          tooltip: 'Play ${entry.key}',
                          icon: const Icon(Icons.play_arrow_rounded),
                          onPressed: () =>
                              library.selectTrack(0, source: entry.value),
                        ),
                        title: Text(
                          entry.key,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        subtitle: Text(switch (entry.key) {
                          'Song radio' => 'Based on ${seed!.title}',
                          'Deep cuts' =>
                            'Rarely played songs by artists you like',
                          'Time machine' => 'Played this month last year',
                          'Forgotten favorites' =>
                            'Liked songs last played over three months ago',
                          'Album roulette' || 'Finish the album' =>
                            '${entry.value.first.album} · ${entry.value.first.artist}',
                          _ => '${entry.value.length} songs',
                        }),
                        children: [
                          for (final (i, t) in entry.value.indexed)
                            CurrentTrackHighlight(
                              track: t,
                              child: ListTile(
                                leading: TrackArtworkWidget(
                                  track: t,
                                  colorIndex: i,
                                ),
                                title: Text(
                                  t.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: Text(t.artist),
                                onTap: () =>
                                    library.selectTrack(i, source: entry.value),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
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
