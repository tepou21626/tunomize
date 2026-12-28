import 'package:tunomize/ui/playlists/widgets/playlist_artwork.dart';
import 'dart:typed_data';
import 'package:tunomize/domain/models/album.dart';
import 'package:tunomize/domain/models/artist.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'cover_fixture.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/playlist.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/playlists/playlist_view_model.dart';
import 'package:tunomize/ui/playlists/widgets/playlists_screen.dart';

class _Library extends Fake with ChangeNotifier implements CollectionViewModel {
  _Library(this.bytes);
  void clearTracks() {
    tracks.clear();
    notifyListeners();
  }

  final Uint8List bytes;
  @override
  final tracks = [
    Track(
      title: 'Road',
      path: 'road',
      artist: 'Singer',
      duration: const Duration(minutes: 3),
    ),
  ];
  @override
  final albums = <Album>[];
  @override
  final artists = <Artist>[];
  @override
  Future<Uint8List?> loadTrackArtwork(Track track) async => bytes;
}

class _Lists extends Fake with ChangeNotifier implements PlaylistViewModel {
  @override
  final playlists = [
    const SystemPlaylist(id: 1, name: 'Liked Songs', trackPaths: []),
    const Playlist(id: 2, name: 'Drive', trackPaths: []),
  ];
  @override
  List<Track> tracksFor(Playlist playlist) => songs;
  List<Track> songs = [];
  Uint8List? saved;
  @override
  bool isLiked(Track track) => false;
  @override
  Future<void> saveArtwork(Playlist playlist, Uint8List image) async {
    saved = image;
  }
}

void main() {
  testWidgets(
    'playlist counts exclude missing files and refresh after a rescan',
    (tester) async {
      final library = _Library(Uint8List(0));
      final lists = _Lists();
      lists.playlists[1] = const Playlist(
        id: 2,
        name: 'Drive',
        trackPaths: ['road', 'missing'],
      );
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<CollectionViewModel>.value(value: library),
            ChangeNotifierProvider<PlaylistViewModel>.value(value: lists),
          ],
          child: const MaterialApp(home: Scaffold(body: PlaylistsScreen())),
        ),
      );
      await tester.pumpAndSettle();
      final card = find.widgetWithText(ListTile, 'Drive');
      expect(
        find.descendant(of: card, matching: find.text('1 song')),
        findsOneWidget,
      );
      library.clearTracks();
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: card, matching: find.text('0 songs')),
        findsOneWidget,
      );
      expect(lists.playlists[1].trackPaths, ['road', 'missing']);
    },
  );
  for (final id in [1, 2]) {
    testWidgets('playlist $id uses the detail header and returns to overview', (
      tester,
    ) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<PlaylistViewModel>.value(
          value: _Lists(),
          child: MaterialApp(
            home: Scaffold(body: PlaylistsScreen(selectedPlaylistId: id)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      if (id == 2) {
        await tester.drag(find.byType(TabBarView), const Offset(-650, 0));
        await tester.pumpAndSettle();
      }
      expect(find.text('PLAYLIST'), findsOneWidget);
      expect(find.text('0 songs'), findsOneWidget);
      expect(find.byTooltip('Play shuffled'), findsOneWidget);
      expect(
        find.byTooltip('Edit playlist artwork'),
        id == 1 ? findsNothing : findsOneWidget,
      );
      await tester.tap(find.byTooltip('All playlists'));
      await tester.pumpAndSettle();
      expect(find.text('Your playlists'), findsOneWidget);
      expect(find.byTooltip('Edit playlist artwork'), findsNothing);
      if (id == 2) {
        final card = find.widgetWithText(ListTile, 'Drive');
        expect(
          find.descendant(of: card, matching: find.byIcon(Icons.edit_rounded)),
          findsNothing,
        );
        await tester.tap(
          find.descendant(of: card, matching: find.byType(PlaylistArtwork)),
        );
        await tester.pumpAndSettle();
        expect(find.text('PLAYLIST'), findsOneWidget);
        expect(find.byTooltip('Edit playlist artwork'), findsOneWidget);
        expect(find.byType(Dialog), findsNothing);
      }
    });
  }
  testWidgets('playlist header opens editor and saves related artwork', (
    tester,
  ) async {
    final library = _Library(
      (await tester.runAsync(() => cover(Colors.green)))!,
    );
    final lists = _Lists()..songs = library.tracks;
    await tester.pumpWidget(
      ChangeNotifierProvider<CollectionViewModel>.value(
        value: library,
        child: ChangeNotifierProvider<PlaylistViewModel>.value(
          value: lists,
          child: const MaterialApp(
            home: Scaffold(body: PlaylistsScreen(selectedPlaylistId: 2)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('3 min'), findsOneWidget);
    await tester.tap(find.byTooltip('Edit playlist artwork'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit artwork'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('From existing artwork'));
    await tester.pumpAndSettle();
    expect(find.text('Related'), findsOneWidget);
    await tester.tap(find.byTooltip('Road').last);
    await tester.pumpAndSettle();
    // Image validation uses the engine's asynchronous codec.
    final save = find.widgetWithText(FilledButton, 'Save');
    for (
      var i = 0;
      i < 100 && tester.widget<FilledButton>(save).onPressed == null;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(lists.saved, same(library.bytes));
  });
}
