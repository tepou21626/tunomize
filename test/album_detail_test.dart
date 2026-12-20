import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:tunomize/ui/core/artwork_picker.dart';
import 'package:tunomize/ui/core/album_accent.dart';
import 'cover_fixture.dart';
import 'package:tunomize/ui/core/artwork_editor.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/album.dart';
import 'package:tunomize/domain/models/artist.dart';
import 'package:tunomize/ui/collection/widgets/artist_views.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'package:tunomize/ui/collection/widgets/album_views.dart';

import 'package:tunomize/ui/playlists/playlist_view_model.dart';

class _Playlists extends Fake with ChangeNotifier implements PlaylistViewModel {
  @override
  bool isLiked(Track track) => false;
}

class _Collection extends Fake
    with ChangeNotifier
    implements CollectionViewModel {
  final requests = <(List<Track>, bool)>[];
  @override
  Future<void> playCollection(
    List<Track> songs, {
    required bool shuffled,
  }) async {
    requests.add((songs, shuffled));
  }

  @override
  final tracks = <Track>[];
  @override
  final albums = <Album>[];
  @override
  final artists = <Artist>[];
  final images = <String, Uint8List>{};
  @override
  Album? albumByName(String name) => null;
  int artworkReads = 0;
  @override
  Future<Uint8List?> loadTrackArtwork(Track track) async {
    artworkReads++;
    return images[track.path];
  }

  @override
  void closeAlbum() {}
  @override
  Artist? artistByName(String name) => null;
  @override
  void closeArtist() {}
}

void main() {
  testWidgets('album plays in disc and numeric track order', (tester) async {
    Track song(String path, int? number, [int? disc]) => Track(
      title: path,
      path: path,
      artist: 'Artist',
      duration: Duration.zero,
      trackNumber: number,
      discNumber: disc,
    );
    final album = Album.ordered(
      name: 'Record',
      songs: [
        song('Finale', 1, 2),
        song('Bonus', null),
        song('Ten', 10, 1),
        song('Two', 2),
      ],
    );
    final library = _Collection()..tracks.addAll(album.songs);
    await tester.pumpWidget(
      ListenableProvider<CollectionViewModel>.value(
        value: library,
        child: MaterialApp(
          home: ListenableProvider<PlaylistViewModel>.value(
            value: _Playlists(),
            child: Scaffold(body: AlbumDetailView(album: album)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Disc 1'), findsOneWidget);
    await tester.tap(find.byTooltip('Play'));
    await tester.scrollUntilVisible(
      find.text('Disc 2'),
      160,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Disc 2'), findsOneWidget);
    expect(library.requests.single.$1.map((t) => t.path), [
      'Two',
      'Ten',
      'Bonus',
      'Finale',
    ]);
  });
  testWidgets(
    'cover accent keeps its hue and contrasts on light and dark surfaces',
    (tester) async {
      final sampled = await tester.runAsync(
        () async => coverColor(await cover(const Color(0xff00cc66))),
      );
      expect(sampled, const Color(0xff00cc66));
      for (final background in [Colors.white, Colors.black]) {
        final accent = readableAccent(sampled!, background);
        expect(accent.g, greaterThan(accent.r));
        final ratio =
            (accent.computeLuminance() + .05) /
            (background.computeLuminance() + .05);
        expect(ratio >= 4.5 || ratio <= 1 / 4.5, isTrue);
      }
    },
  );

  testWidgets(
    'related covers include untagged songs and saved album and artist images',
    (tester) async {
      final library = _Collection();
      final song = Track(
        title: 'Untagged',
        artist: '',
        path: 'one',
        duration: Duration.zero,
      );
      final tagged = Track(
        title: 'Tagged',
        artist: 'Singer',
        album: 'Album',
        path: 'two',
        duration: Duration.zero,
      );
      library.tracks.addAll([song, tagged]);
      await tester.runAsync(() async {
        library.images[song.path] = await cover(Colors.red);
        library.albums.add(
          Album(
            name: 'Album',
            songs: [tagged],
            image: await cover(Colors.blue),
          ),
        );
        library.artists.add(
          Artist(
            name: 'Singer',
            songs: [tagged],
            image: await cover(Colors.green),
          ),
        );
      });
      await tester.pumpWidget(
        ListenableProvider<CollectionViewModel>.value(
          value: library,
          child: MaterialApp(
            home: Scaffold(body: ArtworkPicker(relatedTracks: library.tracks)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Related'), findsOneWidget);
      expect(find.text('Other artwork'), findsNothing);
      for (final label in ['Untagged', 'Album', 'Singer']) {
        expect(find.byTooltip(label), findsOneWidget);
      }
    },
  );

  testWidgets('related artwork wins duplicates and matches artist or album', (
    tester,
  ) async {
    final library = _Collection();
    Track song(String artist, String album) => Track(
      title: album,
      artist: artist,
      album: album,
      path: album,
      duration: Duration.zero,
    );
    library.tracks.addAll([
      song('Other', 'Duplicate'),
      song('Other', 'Unrelated'),
      song(' singer ', 'Another record'),
      song('Guest', 'Record'),
    ]);
    await tester.runAsync(() async {
      final green = await cover(Colors.green);
      library.images.addAll({
        'Duplicate': green,
        'Unrelated': await cover(Colors.blue),
        'Another record': green,
        'Record': await cover(Colors.orange),
      });
    });
    await tester.pumpWidget(
      ListenableProvider<CollectionViewModel>.value(
        value: library,
        child: MaterialApp(
          home: Scaffold(
            body: ArtworkPicker(relatedTracks: [song('Singer', 'record')]),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final reads = library.artworkReads;
    tester.element(find.byType(ArtworkPicker)).markNeedsBuild();
    await tester.pumpAndSettle();
    expect(library.artworkReads, reads);
    final divider = tester.getTopLeft(find.text('Other artwork')).dy;
    expect(find.text('Related'), findsOneWidget);
    expect(find.byTooltip('Duplicate'), findsNothing);
    for (final name in ['Another record', 'Record']) {
      expect(tester.getTopLeft(find.byTooltip(name)).dy, lessThan(divider));
    }
    expect(
      tester.getTopLeft(find.byTooltip('Unrelated')).dy,
      greaterThan(divider),
    );
  });

  for (final artist in [true, false]) {
    final kind = artist ? 'Artist' : 'Album';
    testWidgets('$kind header opens the shared artwork editor', (tester) async {
      final songs = [
        Track(
          title: 'Song',
          artist: 'Singer',
          path: 'song',
          duration: Duration.zero,
        ),
      ];
      final library = _Collection();
      await tester.pumpWidget(
        ListenableProvider<CollectionViewModel>.value(
          value: library,
          child: MaterialApp(
            home: Scaffold(
              body: artist
                  ? ArtistDetailView(
                      artist: Artist(name: 'Example', songs: songs),
                    )
                  : AlbumDetailView(
                      album: Album(name: 'Example', songs: songs),
                    ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Play'));
      await tester.tap(find.byTooltip('Play shuffled'));
      expect(library.requests, [(songs, false), (songs, true)]);
      final name = find.text('Example');
      final rest = tester.getRect(name);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(rest.center);
      await tester.pumpAndSettle();
      expect(tester.getRect(name).width, greaterThan(rest.width));
      expect(
        tester.binding.mouseTracker.debugDeviceActiveCursor(1),
        SystemMouseCursors.click,
      );
      expect(find.byIcon(Icons.edit_outlined), findsNothing);
      await tester.tap(name);
      await tester.pumpAndSettle();
      expect(find.text('$kind details'), findsOneWidget);
      expect(find.byType(ArtworkEditor), findsOneWidget);
      await tester.tap(find.text('Edit artwork'));
      await tester.pumpAndSettle();
      expect(find.text('From file'), findsOneWidget);
      await tester.tap(find.text('From existing artwork'));
      await tester.pumpAndSettle();
      expect(find.text('Existing artwork'), findsOneWidget);
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      expect(find.text('$kind details'), findsOneWidget);
    });
  }

  testWidgets('artist header adapts to narrow and wide layouts', (
    tester,
  ) async {
    final artist = Artist(
      name: 'A long artist name for a small screen',
      songs: [
        Track(
          title: 'Track',
          artist: 'Artist',
          path: 'song',
          duration: const Duration(minutes: 65),
        ),
      ],
    );
    for (final width in [320.0, 800.0]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: width,
              child: ListenableProvider<CollectionViewModel>.value(
                value: _Collection(),
                child: ArtistDetailView(artist: artist),
              ),
            ),
          ),
        ),
      );
      expect(find.text('1 song  ·  1 hr 5 min'), findsOneWidget);
      expect(find.byTooltip('All artists'), findsOneWidget);
      expect(
        tester.getSize(find.byType(ClipRRect).first).width,
        greaterThan(68),
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('album header scrolls when the player leaves only 80 pixels', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(852, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final album = Album(
      name: 'Album',
      songs: [
        Track(
          title: 'Song',
          artist: 'Artist',
          path: 'song',
          duration: Duration.zero,
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 80.1,
            child: ListenableProvider<CollectionViewModel>.value(
              value: _Collection(),
              child: AlbumDetailView(album: album),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final title = find.text('Album');
    final initial = tester.getTopLeft(title).dy;
    await tester.drag(title, const Offset(0, -50));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(title).dy, lessThan(initial));
  });
}
