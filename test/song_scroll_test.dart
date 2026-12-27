import 'package:tunomize/ui/core/desktop_hover.dart';
import 'package:tunomize/ui/core/track_list_item_widget.dart';
import 'dart:typed_data';
import 'cover_fixture.dart';

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'package:tunomize/ui/core/track_artwork_widget.dart';
import 'package:tunomize/ui/collection/widgets/track_list_view.dart';
import 'package:tunomize/ui/playlists/playlist_view_model.dart';
import 'package:tunomize/data/repositories/albums_repository.dart';
import 'package:tunomize/data/repositories/tracks_repository.dart';
import 'package:tunomize/data/services/database_service.dart';
import 'package:tunomize/data/services/file_service.dart';

class _Tracks extends Fake implements TracksRepository {
  @override
  final isInit = ValueNotifier(false);
}

class _Files extends Fake implements FileService {
  int reads = 0;
  @override
  Future<Uint8List?> loadEmbeddedAlbumCover(String filePath) async {
    reads++;
    return Uint8List(10);
  }
}

class _Playlists extends Fake with ChangeNotifier implements PlaylistViewModel {
  int checks = 0;
  @override
  bool isLiked(Track track) {
    checks++;
    return false;
  }
}

class _Library extends Fake with ChangeNotifier implements CollectionViewModel {
  final requests = <String>[];
  final fallbacks = <String>[];
  Uint8List? cached, embedded;
  @override
  Future<Uint8List?> loadThumbnailFallback(Track track) async {
    fallbacks.add(track.path);
    return embedded;
  }

  @override
  late final tracks = List.generate(
    10000,
    (i) => Track(
      title: 'Song $i',
      artist: 'Artist',
      path: '$i',
      duration: Duration.zero,
    ),
  );

  @override
  Future<Uint8List?> loadTrackArtwork(Track track) async {
    requests.add(track.path);
    return cached;
  }
}

void main() {
  testWidgets('returning during a drag shows the cached preview immediately', (
    tester,
  ) async {
    final library = _Library()
      ..cached = await tester.runAsync(() => cover(Colors.red));
    library.embedded = library.cached;
    await tester.pumpWidget(
      ChangeNotifierProvider<CollectionViewModel>.value(
        value: library,
        child: MaterialApp(
          home: ListView.builder(
            itemExtent: 80,
            itemCount: 100,
            itemBuilder: (_, i) =>
                TrackArtworkWidget(track: library.tracks[i], colorIndex: i),
          ),
        ),
      ),
    );
    await tester.pump();
    final first = find.byWidgetPredicate(
      (w) => w is TrackArtworkWidget && w.colorIndex == 0,
    );
    final images = find.descendant(of: first, matching: find.byType(Image));
    final provider = tester.widget<Image>(images).image;
    await tester.runAsync(() => precacheImage(provider, tester.element(first)));
    await tester.pump();
    library.requests.clear();
    final drag = await tester.startGesture(const Offset(300, 500));
    await drag.moveBy(const Offset(0, -40));
    await drag.moveBy(const Offset(0, -1600));
    await tester.pump();
    expect(first, findsNothing);
    await drag.moveBy(const Offset(0, 1600));
    await tester.pump();
    expect(tester.widget<Image>(images).image, provider);
    expect(
      find.descendant(
        of: first,
        matching: find.byType(TrackArtworkPlaceholder),
      ),
      findsNothing,
    );
    expect(library.requests, isEmpty);
    expect(library.fallbacks, isEmpty);
    await drag.cancel();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 300));
    expect(library.fallbacks, contains('0'));
  });

  testWidgets('unusable thumbnail retries once and resets for the next track', (
    tester,
  ) async {
    final library = _Library()..cached = Uint8List(0);
    library.embedded = await tester.runAsync(() => cover(Colors.red));
    Widget row(int i) => ChangeNotifierProvider<CollectionViewModel>.value(
      value: library,
      child: MaterialApp(
        home: TrackArtworkWidget(track: library.tracks[i], colorIndex: 0),
      ),
    );
    await tester.pumpWidget(row(0));
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsOneWidget);
    final preview = tester.element(find.byType(Image));
    await tester.pumpWidget(row(0));
    await tester.pumpAndSettle();
    expect(library.fallbacks, ['0']);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(find.byType(Image), findsNWidgets(2));
    expect(tester.element(find.byType(Image).first), same(preview));
    final image = tester.widget<Image>(find.byType(Image).last);
    expect((image.image as ResizeImage).policy, ResizeImagePolicy.fit);
    expect(library.fallbacks, ['0']);
    library.cached = library.embedded;
    await tester.pumpWidget(row(1));
    await tester.pumpAndSettle();
    expect(library.fallbacks, ['0']);
  });

  testWidgets(
    'song lifts and scales on hover without moving the next row',
    (tester) async {
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<CollectionViewModel>.value(
              value: _Library(),
            ),
            ChangeNotifierProvider<PlaylistViewModel>.value(
              value: _Playlists(),
            ),
          ],
          child: const MaterialApp(home: Scaffold(body: TrackListView())),
        ),
      );
      await tester.pumpAndSettle();
      final row = find.byType(TrackListItemWidget).first;
      final pop = find
          .descendant(of: row, matching: find.byType(HoverPop))
          .first;
      final surface = find
          .descendant(of: pop, matching: find.byType(Material))
          .first;
      final next = find.byType(TrackListItemWidget).at(1);
      final nextBounds = tester.getRect(next);
      Rect bounds() {
        final box = tester.renderObject<RenderBox>(surface);
        return Rect.fromPoints(
          box.localToGlobal(Offset.zero),
          box.localToGlobal(box.size.bottomRight(Offset.zero)),
        );
      }

      final rest = bounds();
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      const outside = Offset(-10, -10);
      await mouse.addPointer(location: outside);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(rest.center);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      final halfway = bounds();
      expect(halfway.width, greaterThan(rest.width));
      await tester.pumpAndSettle();
      if (windowsClickCursor != null) {
        expect(find.byTooltip('Queue song'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      expect(bounds().width, greaterThan(halfway.width));
      expect(bounds().center.dy, lessThan(rest.center.dy));
      expect(tester.getRect(next), nextBounds);
      await mouse.moveTo(outside);
      await tester.pumpAndSettle();
      expect(bounds(), rest);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.linux,
      TargetPlatform.windows,
    }),
  );

  test('returning past 32 covers reuses the original image bytes', () async {
    final files = _Files();
    final albums = AlbumsRepository(
      tracksRepository: _Tracks(),
      databaseService: DatabaseService(),
      fileService: files,
    );
    addTearDown(albums.dispose);
    final tracks = _Library().tracks;
    final first = await albums.artworkForTrack(tracks.first);
    for (final track in tracks.skip(1).take(100)) {
      await albums.artworkForTrack(track);
    }
    expect(await albums.artworkForTrack(tracks.first), same(first));
    expect(
      await albums.artworkForTrack(tracks.first, embeddedOnly: true),
      same(first),
    );
    expect(files.reads, 101);
  });

  testWidgets('large scrollbar jumps only build nearby song rows', (
    tester,
  ) async {
    final library = _Library();
    final playlists = _Playlists();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<CollectionViewModel>.value(value: library),
          ChangeNotifierProvider<PlaylistViewModel>.value(value: playlists),
        ],
        child: const MaterialApp(home: Scaffold(body: TrackListView())),
      ),
    );
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable))
        .position;
    playlists.checks = 0;
    library.requests.clear();
    for (final fraction in [0.8, 0.2, 0.95, 0.03]) {
      position.jumpTo(position.maxScrollExtent * fraction);
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(library.requests, isEmpty);
    final title = find.text('Song 302');
    final preview = tester.getRect(title);
    await tester.pump(const Duration(milliseconds: 200));
    expect(playlists.checks, inInclusiveRange(1, 29));
    expect(library.requests, contains('302'));
    expect(library.requests.length, lessThan(30));
    expect(library.fallbacks, isEmpty);
    final row = find.ancestor(
      of: title,
      matching: find.byType(TrackListItemWidget),
    );
    final bounds = tester.getRect(row);
    final artist = find.descendant(of: row, matching: find.text('Artist'));
    expect(tester.getRect(title).topLeft, preview.topLeft);
    expect(tester.getRect(artist).bottom, lessThan(bounds.bottom - 5));
    for (final type in [TrackArtworkWidget, IconButton]) {
      final child = find.descendant(of: row, matching: find.byType(type)).first;
      expect(tester.getCenter(child).dy, closeTo(bounds.center.dy, 0.1));
    }
  });

  testWidgets('fast scrolling skips transient covers and loads settled rows', (
    tester,
  ) async {
    final library = _Library();
    await tester.pumpWidget(
      ChangeNotifierProvider<CollectionViewModel>.value(
        value: library,
        child: MaterialApp(
          home: ListView.builder(
            itemCount: 10000,
            itemExtent: 80,
            itemBuilder: (_, i) => TrackArtworkWidget(
              track: Track(
                title: 'Song $i',
                artist: 'Artist',
                path: '$i',
                duration: Duration.zero,
              ),
              colorIndex: i,
            ),
          ),
        ),
      ),
    );
    expect(library.requests, contains('0'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(library.fallbacks, contains('0'));
    expect(library.fallbacks, isNot(contains('9')));
    library.fallbacks.clear();
    final drag = await tester.startGesture(const Offset(300, 500));
    await drag.moveBy(const Offset(0, -40));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(library.fallbacks, isEmpty);
    await drag.moveBy(const Offset(0, -1600));
    await tester.pump();
    expect(
      find.byWidgetPredicate(
        (w) => w is TrackArtworkWidget && w.colorIndex == 22,
      ),
      findsOneWidget,
    );
    expect(library.requests, isNot(contains('22')));
    await drag.moveBy(const Offset(0, -1600));
    await tester.pump();
    await drag.cancel();
    await tester.pump(const Duration(milliseconds: 120));
    expect(library.requests, isNot(contains('22')));
    expect(library.requests, contains('42'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(library.fallbacks, contains('42'));
    expect(library.fallbacks, isNot(contains('22')));
  });
}
