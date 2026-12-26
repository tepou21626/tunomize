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
    return Scaffold(
      appBar: AppBar(
        title: const Text('Discover'),
        actions: [
          IconButton(
            tooltip: 'New picks',
            icon: const Icon(Icons.refresh),
            onPressed: () => setState(() => mixes = null),
          ),
        ],
      ),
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
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              for (final entry in lists.entries)
                if (entry.value.isNotEmpty)
                  Card(
                    child: ExpansionTile(
                      leading: IconButton(
                        tooltip: 'Play ${entry.key}',
                        icon: const Icon(Icons.play_circle_fill),
                        onPressed: () =>
                            library.selectTrack(0, source: entry.value),
                      ),
                      title: Text(entry.key),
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
                          ListTile(
                            title: Text(t.title),
                            subtitle: Text(t.artist),
                            onTap: () =>
                                library.selectTrack(i, source: entry.value),
                          ),
                      ],
                    ),
                  ),
              if (seed == null)
                const ListTile(
                  title: Text('Select a song to start song radio.'),
                ),
              if (lists['Time machine']!.isEmpty)
                const ListTile(
                  title: Text(
                    'Time machine will appear when you have listening history from this month last year.',
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
