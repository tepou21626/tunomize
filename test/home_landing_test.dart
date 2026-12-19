import 'dart:typed_data';
import 'package:tunomize/data/repositories/playback_repository.dart';

import 'package:flutter/gestures.dart';
import 'package:tunomize/ui/collection/widgets/collection_screen.dart';
import 'package:tunomize/ui/player/widgets/player_screen.dart';
import 'package:tunomize/ui/player/widgets/player_background.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/playlist.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'package:tunomize/ui/home/widgets/home_landing.dart';
import 'package:tunomize/ui/player/player_view_model.dart';
import 'package:tunomize/ui/playlists/playlist_view_model.dart';

class _Playback extends Fake implements PlaybackRepository {
  @override
  final shuffle = ValueNotifier(false);
  @override
  final repeat = ValueNotifier(false);
}

class _Library extends Fake with ChangeNotifier implements CollectionViewModel {
  @override
  final tracks = <Track>[];
  @override
  Future<Uint8List?> loadTrackArtwork(Track track) async => null;
}

class _Lists extends Fake with ChangeNotifier implements PlaylistViewModel {
  @override
  Playlist? get activePlaylist => null;
  @override
  bool isLiked(Track track) => false;
  @override
  final playlists = [const Playlist(id: 1, name: 'Drive', trackPaths: [])];
}

class _Player extends Fake with ChangeNotifier implements PlayerViewModel {
  @override
  final activeTrackPosition = ValueNotifier(Duration.zero);
  @override
  final activeTrackDuration = ValueNotifier(Duration.zero);
  @override
  final currentVolume = ValueNotifier(.5);
  @override
  final ValueNotifier<Track?> selectedTrack = ValueNotifier<Track?>(null);
  @override
  final ValueNotifier<TrackStatus> selectedTrackStatus = ValueNotifier(
    TrackStatus.PAUSED,
  );
  @override
  final selectedAlbumCover = ValueNotifier<Uint8List?>(null);
  @override
  void toggleTrackStatus() => selectedTrackStatus.value =
      selectedTrackStatus.value == TrackStatus.PLAYING
      ? TrackStatus.PAUSED
      : TrackStatus.PLAYING;
}

void main() {
  testWidgets('player slides up from the bottom without a border', (
    tester,
  ) async {
    final player = _Player();
    player.selectedTrack.value = Track(
      title: 'Song',
      artist: 'Singer',
      path: 'a',
      duration: Duration.zero,
    );
    final lists = _Lists();
    final playback = _Playback();
    Widget app(bool expanded) => MultiProvider(
      providers: [
        ChangeNotifierProvider<PlayerViewModel>.value(value: player),
        ChangeNotifierProvider<PlaylistViewModel>.value(value: lists),
        Provider<PlaybackRepository>.value(value: playback),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: PlayerScreen(isExpanded: expanded, onToggleExpanded: () {}),
        ),
      ),
    );
    await tester.pumpWidget(app(false));
    final panel = find.byType(PlayerBackground);
    final start = tester.getRect(panel);
    await tester.pumpWidget(app(true));
    await tester.pump(const Duration(milliseconds: 180));
    final middle = tester.getRect(panel);
    await tester.pumpAndSettle();
    final end = tester.getRect(panel);
    expect(middle.top, inExclusiveRange(end.top, start.top));
    expect(middle.bottom, start.bottom);
    expect(end.bottom, start.bottom);
    final decoration =
        tester
                .widget<AnimatedContainer>(
                  find
                      .descendant(
                        of: panel,
                        matching: find.byType(AnimatedContainer),
                      )
                      .first,
                )
                .decoration
            as BoxDecoration;
    expect(decoration.border, isNull);
    expect(decoration.borderRadius, isNull);
    await tester.pumpWidget(app(false));
    await tester.pumpAndSettle();
    expect(tester.getRect(panel), start);
  });

  testWidgets('collapsed player lifts on hover and still expands on tap', (
    tester,
  ) async {
    final player = _Player();
    player.selectedTrack.value = Track(
      title: 'Song',
      artist: 'Singer',
      path: 'a',
      duration: Duration.zero,
    );
    var expanded = false;
    await tester.pumpWidget(
      ChangeNotifierProvider<PlayerViewModel>.value(
        value: player,
        child: MaterialApp(
          home: Scaffold(
            body: PlayerScreen(
              isExpanded: false,
              onToggleExpanded: () => expanded = true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Expand player'), findsNothing);
    void expectFlushPlayer() {
      final background = find
          .descendant(
            of: find.byType(PlayerBackground),
            matching: find.byType(DecoratedBox),
          )
          .first;
      final bounds = tester.getRect(background);
      final screen = tester.getRect(find.byType(Scaffold));
      expect(bounds.bottomLeft, screen.bottomLeft);
      expect(bounds.bottomRight, screen.bottomRight);
    }

    expectFlushPlayer();
    final title = find.text('Song');
    final rest = tester.getCenter(title);
    final point = Offset(400, rest.dy);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(point);
    await tester.pumpAndSettle();
    expect(tester.getCenter(title).dy, rest.dy - 4);
    expectFlushPlayer();
    await tester.tapAt(point);
    expect(expanded, isTrue);
    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(tester.getCenter(title), rest);
  });

  testWidgets('home links and playback motion on a narrow screen', (
    tester,
  ) async {
    final player = _Player();
    final library = _Library();
    int? page, playlist;
    final destinations = <(int, String)>[];
    Widget app(bool reduced) => MultiProvider(
      providers: [
        Provider<OpenCollection>.value(
          value: (tab, name) => destinations.add((tab, name)),
        ),
        ChangeNotifierProvider<PlayerViewModel>.value(value: player),
        ChangeNotifierProvider<CollectionViewModel>.value(value: library),
        ChangeNotifierProvider<PlaylistViewModel>.value(value: _Lists()),
      ],
      child: MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduced),
          child: Scaffold(
            body: SizedBox(
              width: 360,
              child: HomeLanding(
                onNavigate: (i) => page = i,
                onPlaylist: (i) => playlist = i,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpWidget(app(false));
    await tester.tap(find.text('Settings'));
    await tester.tap(find.text('Drive'));
    expect(page, 2);
    expect(playlist, 1);
    library.tracks.add(
      Track(
        title: 'A very long song title for a small display',
        artist: 'Singer',
        album: 'Record',
        path: 'a',
        duration: Duration.zero,
      ),
    );
    player.selectedTrack.value = library.tracks.first;
    await tester.pumpWidget(app(false));
    await tester.pumpAndSettle();
    expect(find.text('Daily picks'), findsOneWidget);
    for (final i in [0, 1]) {
      await tester.tap(find.text('Singer').at(i));
      await tester.tap(find.text('Record').at(i));
    }
    expect(destinations, [
      (1, 'Singer'),
      (2, 'Record'),
      (1, 'Singer'),
      (2, 'Record'),
    ]);
    await tester.tap(find.text('Resume'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('NOW PLAYING'), findsOneWidget);
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    await tester.tap(find.text('Pause'));
    await tester.pumpAndSettle();
    expect(find.text('PAUSED'), findsOneWidget);
    await tester.pumpWidget(app(true));
    await tester.tap(find.text('Resume'));
    await tester.pumpAndSettle();
    expect(find.text('NOW PLAYING'), findsOneWidget);
  });
}
