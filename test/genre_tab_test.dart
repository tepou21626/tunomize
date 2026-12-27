import 'package:tunomize/domain/models/playlist.dart';
import 'package:tunomize/ui/home/widgets/home_landing.dart';
import 'package:tunomize/ui/player/player_view_model.dart';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'package:tunomize/ui/collection/widgets/collection_screen.dart';
import 'package:tunomize/ui/core/track_list_item_widget.dart';
import 'package:tunomize/ui/playlists/playlist_view_model.dart';

class _Library extends Fake with ChangeNotifier implements CollectionViewModel {
  @override
  final playCountRevision = ValueNotifier(0);
  @override
  final tracks = <Track>[];
  String? removed;
  @override
  Future<List<String>> deleteGenre(String name) async {
    removed = name;
    return [];
  }

  List<Track>? queue;
  int? index;
  @override
  Future<void> selectTrack(int index, {List<Track>? source}) async {
    queue = source;
    this.index = index;
  }

  @override
  Future<Uint8List?> loadTrackArtwork(Track track) async => null;
}

class _Playlists extends Fake with ChangeNotifier implements PlaylistViewModel {
  @override
  bool isLiked(Track track) => false;
  @override
  final playlists = [const Playlist(id: 1, name: 'Mix', trackPaths: [])];
  @override
  Playlist get lastPlayedPlaylist => playlists.first;
}

class _Player extends Fake with ChangeNotifier implements PlayerViewModel {
  @override
  final selectedTrack = ValueNotifier<Track?>(null);
  @override
  final selectedTrackStatus = ValueNotifier(TrackStatus.PAUSED);
  @override
  final selectedAlbumCover = ValueNotifier<Uint8List?>(null);
}

void main() {
  testWidgets(
    'daily genre opens filtered Library and last playlist follows shortcuts',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1100));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final library = _Library()
        ..tracks.add(
          Track(
            title: 'Song',
            path: 'song.mp3',
            artist: 'Artist',
            duration: Duration.zero,
            genres: [' Jazz '],
          ),
        );
      final destination = ValueNotifier<(int, String)?>(null);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ListenableProvider<CollectionViewModel>.value(value: library),
            ListenableProvider<PlaylistViewModel>.value(value: _Playlists()),
            ListenableProvider<PlayerViewModel>.value(value: _Player()),
            Provider<OpenCollection>.value(
              value: (tab, name) => destination.value = (tab, name),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: ValueListenableBuilder(
                valueListenable: destination,
                builder: (context, target, _) => target == null
                    ? HomeLanding(onNavigate: (_) {}, onPlaylist: (_) {})
                    : CollectionScreen(tab: target.$1, initialGenre: target.$2),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text('Last played playlist')).dy,
        greaterThan(tester.getTopLeft(find.text('Playlists')).dy),
      );
      expect(find.text('Your library'), findsOneWidget);
      await tester.tap(find.text('Jazz'));
      await tester.pumpAndSettle();
      expect(destination.value, (3, 'Jazz'));
      expect(
        tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
        isTrue,
      );
      expect(find.text('Song'), findsOneWidget);
    },
  );
  for (final width in [800.0, 360.0]) {
    testWidgets('Genre filtering and playback at width $width', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      Track song(String title, List<String>? genres) => Track(
        title: title,
        path: title,
        artist: 'Artist',
        duration: Duration.zero,
        genres: genres,
        tags: title == 'First' ? ['Focus', 'Rock'] : [],
      );
      final library = _Library()
        ..tracks.addAll([
          song('Other', null),
          song('First', ['Jazz']),
          song('Second', [' jazz ', 'Rock']),
          song('Third', ['Rock']),
        ]);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ListenableProvider<CollectionViewModel>.value(value: library),
            ListenableProvider<PlaylistViewModel>.value(value: _Playlists()),
          ],
          child: const MaterialApp(home: CollectionScreen(tab: 3)),
        ),
      );
      final rows = find.byType(TrackListItemWidget);
      expect(rows, findsNothing);
      expect(find.byType(CheckboxListTile), findsNWidgets(4));
      Future<void> tap(String text) async {
        await tester.tap(find.text(text));
        await tester.pumpAndSettle();
      }

      await tester.tap(find.byTooltip('Delete genre Jazz'));
      await tester.pumpAndSettle();
      expect(find.textContaining('from 2 songs'), findsOneWidget);
      await tap('Cancel');
      expect(library.removed, isNull);
      await tester.tap(find.byTooltip('Delete genre Jazz'));
      await tester.pumpAndSettle();
      await tap('Delete genre');
      expect(library.removed, 'Jazz');
      await tap('Jazz');
      expect(rows, findsNWidgets(2));
      await tester.enterText(find.byType(TextField), 'RO');
      await tester.pumpAndSettle();
      expect(find.text('Jazz'), findsNothing);
      await tester.tap(find.text('Rock').first);
      await tester.pumpAndSettle();
      expect(rows, findsNWidgets(3));
      await tap('AND');
      expect(rows, findsOneWidget);
      expect(find.text('Second'), findsOneWidget);
      await tester.tapAt(tester.getTopLeft(rows) + const Offset(12, 40));
      await tester.pumpAndSettle();
      expect(library.queue, [library.tracks[2]]);
      expect(library.index, 0);
      await tap('OR');
      expect(rows, findsNWidgets(3));
      await tap('Clear (2)');
      expect(rows, findsNothing);
      await tester.enterText(find.byType(TextField), 'FO');
      await tester.pumpAndSettle();
      expect(find.text('Rock'), findsNothing);
      expect(find.text('No genres found'), findsOneWidget);
      await tap('Focus');
      expect(find.text('First'), findsOneWidget);
      expect(rows, findsOneWidget);
      await tap('Clear (1)');
      await tester.enterText(find.byType(TextField), 'rock');
      await tester.pumpAndSettle();
      expect(find.text('Rock'), findsNWidgets(2));
      await tester.tap(find.text('Rock').last);
      await tester.pumpAndSettle();
      expect(find.text('First'), findsOneWidget);
      await tester.tap(find.text('Rock').first);
      await tester.pumpAndSettle();
      expect(rows, findsNWidgets(3));
      await tap('AND');
      expect(rows, findsNothing);
    });
  }
}
