import 'package:tunomize/domain/smart_shuffle.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tunomize/domain/models/smart_rule.dart';
import 'package:tunomize/ui/playlists/widgets/smart_dialog.dart';
import 'package:tunomize/ui/home/widgets/listening_stats.dart';
import 'package:tunomize/data/services/listening_log.dart';
import 'package:tunomize/data/services/database_service.dart';
import 'package:tunomize/ui/player/widgets/queue_screen.dart';
import 'dart:typed_data';
import 'package:tunomize/ui/player/widgets/listening_screen.dart';
import 'package:tunomize/data/services/studio_preview.dart';
import 'cover_fixture.dart';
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
import 'package:tunomize/ui/home/widgets/music_background.dart';
import 'package:tunomize/ui/core/playback_motion.dart';
import 'package:tunomize/ui/player/player_view_model.dart';
import 'package:tunomize/ui/playlists/playlist_view_model.dart';

class _Preview extends Fake with ChangeNotifier implements StudioPreview {
  @override
  bool active = false;

  void toggle() {
    active = !active;
    notifyListeners();
  }
}

class _Playback extends Fake implements PlaybackRepository {
  @override
  final shuffle = ValueNotifier(false);
  @override
  final shuffleMode = ValueNotifier(ShuffleMode.random);
  @override
  void selectShuffleMode(ShuffleMode mode) => shuffleMode.value = mode;
  @override
  final repeat = ValueNotifier(false);
}

class _Library extends Fake with ChangeNotifier implements CollectionViewModel {
  @override
  final tracks = <Track>[];
  late List<Track> queue;
  @override
  Future<void> selectTrack(int index, {List<Track>? source}) async {
    queue = source!;
  }

  @override
  Future<Uint8List?> loadTrackArtwork(Track track) async => null;
}

class _Lists extends Fake with ChangeNotifier implements PlaylistViewModel {
  SmartRule? savedRule;
  @override
  Future<void> saveSmart(
    String name,
    SmartRule rule, {
    Playlist? editing,
  }) async {
    savedRule = rule;
  }

  @override
  Playlist? lastPlayedPlaylist;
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
  final ValueNotifier<Uint8List?> selectedAlbumCover = ValueNotifier(null);
  @override
  void toggleTrackStatus() => selectedTrackStatus.value =
      selectedTrackStatus.value == TrackStatus.PLAYING
      ? TrackStatus.PAUSED
      : TrackStatus.PLAYING;
}

class _History extends Fake implements ListeningLog {
  int plays = 5;

  @override
  Future<List<Map<String, Object?>>> days() async => [
    {
      'day': DatabaseService.dayKey(DateTime.now()),
      'millis': 123000,
      'plays': plays,
    },
  ];
}

void main() {
  testWidgets('smart editor previews rules and rejects reversed ranges', (
    tester,
  ) async {
    final lists = _Lists();
    final library = _Library();
    library.tracks.add(
      Track(
        path: 'a',
        title: 'Evening',
        artist: 'Band',
        genres: ['Jazz'],
        duration: Duration.zero,
      ),
    );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<CollectionViewModel>.value(value: library),
          ChangeNotifierProvider<PlaylistViewModel>.value(value: lists),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => smartDialog(context),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    Future<void> type(int field, String text) async {
      await tester.enterText(find.byType(TextFormField).at(field), text);
      await tester.pump();
    }

    await type(0, 'Mix');
    await type(2, 'Pop');
    expect(find.text('0 matching songs'), findsOneWidget);
    await type(2, 'Jazz');
    expect(find.text('1 matching song'), findsOneWidget);
    await type(5, '3');
    await type(6, '0');
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await type(5, '0');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(lists.savedRule?.genre, 'Jazz');
    expect(lists.savedRule?.maxPlays, 0);
  });
  testWidgets('statistics refreshes, switches periods and ranks genres', (
    tester,
  ) async {
    final history = _History();
    final library = _Library();
    library.tracks.add(
      Track(
        path: 'a',
        title: 'Evening',
        artist: 'Band',
        genres: ['Jazz'],
        duration: Duration.zero,
        playCount: 12,
      ),
    );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<CollectionViewModel>.value(value: library),
          Provider<ListeningLog>.value(value: history),
        ],
        child: const MaterialApp(home: ListeningStats()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('2m 3s · 5 plays'), findsOneWidget);
    history.plays = 6;
    await tester.tap(find.byTooltip('Refresh'));
    await tester.pumpAndSettle();
    expect(find.text('2m 3s · 6 plays'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    await tester.tap(find.text('6 months'));
    await tester.pumpAndSettle();
    expect(find.text('Today'), findsNothing);
    await tester.ensureVisible(find.text('Genres'));
    await tester.tap(find.text('Genres'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -350));
    await tester.pumpAndSettle();
    expect(find.text('Jazz'), findsOneWidget);
    expect(find.text('12'), findsOneWidget);
  });
  testWidgets(
    'immersive and compact players share transport and expose controls',
    (tester) async {
      final player = _Player();
      player.selectedTrack.value = Track(
        title: 'Orbit',
        artist: 'Band',
        duration: Duration.zero,
        path: 'a',
      );
      Widget app(Widget child) => ChangeNotifierProvider<PlayerViewModel>.value(
        value: player,
        child: MaterialApp(home: child),
      );
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(app(const ListeningScreen()));
      expect(find.byTooltip('Synced lyrics'), findsOneWidget);
      await tester.tap(find.byTooltip('Equalizer'));
      await tester.pumpAndSettle();
      expect(find.byType(Slider), findsNWidgets(5));
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Play'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Pause'), findsOneWidget);
      await tester.tap(find.byTooltip('Visualizer'));
      await tester.pumpAndSettle();
      for (final name in ['Off', 'Wave', 'Bars', 'Dots']) {
        expect(find.text(name), findsOneWidget);
      }
      await tester.tap(find.text('Off'));
      await tester.pumpAndSettle();
      var pinned = false;
      await tester.pumpWidget(
        app(ListeningScreen(onRestore: () {}, onPin: () => pinned = true)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Always on top'));
      expect(pinned, isTrue);
      expect(find.byTooltip('Pause'), findsOneWidget);
    },
  );
  testWidgets('holding shuffle opens all five modes', (tester) async {
    final playback = _Playback();
    await tester.pumpWidget(
      Provider<PlaybackRepository>.value(
        value: playback,
        child: const MaterialApp(home: Scaffold(body: QueueModes())),
      ),
    );
    await tester.longPress(find.byIcon(Icons.shuffle));
    await tester.pumpAndSettle();
    for (final mode in ShuffleMode.values) {
      expect(find.text(mode.label), findsOneWidget);
    }
    await tester.tap(find.text('Balanced'));
    await tester.pumpAndSettle();
    expect(playback.shuffleMode.value, ShuffleMode.balanced);
  });
  testWidgets('daily previews open longer queues scoped to their section', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1000, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final library = _Library();
    for (var i = 0; i < 12; i++) {
      library.tracks.add(
        Track(
          title: 'Song $i',
          artist: 'Singer',
          path: '$i',
          duration: Duration.zero,
          genres: i < 8 ? [' Jazz ', 'jazz'] : [' '],
        ),
      );
    }
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<PlayerViewModel>.value(value: _Player()),
          ChangeNotifierProvider<CollectionViewModel>.value(value: library),
          ChangeNotifierProvider<PlaylistViewModel>.value(value: _Lists()),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: HomeLanding(onNavigate: (_) {}, onPlaylist: (_) {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Genre of the day'), findsOneWidget);
    expect(find.widgetWithText(ActionChip, 'Jazz'), findsOneWidget);
    final rows = find.byType(ListTile);
    expect(rows, findsNWidgets(12));
    await tester.tap(rows.first);
    expect(library.queue, unorderedEquals(library.tracks));
    await tester.tap(rows.at(6));
    expect(library.queue, unorderedEquals(library.tracks.take(8)));
  });

  testWidgets(
    'background runs only during playback and respects reduced motion',
    (tester) async {
      final player = _Player();
      final preview = _Preview();
      Widget app(bool reduced) => ChangeNotifierProvider<PlayerViewModel>.value(
        value: player,
        child: MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: reduced),
            child: MusicBackground(preview: preview),
          ),
        ),
      );
      await tester.pumpWidget(app(false));
      final paint = find.descendant(
        of: find.byType(PlaybackCanvas),
        matching: find.byType(CustomPaint),
      );
      final painter = tester.widget<CustomPaint>(paint).painter!;
      var ticks = 0;
      void count() => ticks++;
      painter.addListener(count);
      addTearDown(() => painter.removeListener(count));
      const step = Duration(milliseconds: 100);
      await tester.pump(step);
      expect(ticks, 0);
      player.toggleTrackStatus();
      await tester.pump();
      await tester.pump(step);
      await tester.pump(step);
      expect(ticks, greaterThan(0));
      player.toggleTrackStatus();
      await tester.pump();
      final paused = ticks;
      await tester.pump(step);
      expect(ticks, paused);
      preview.toggle();
      await tester.pump();
      await tester.pump(step);
      await tester.pump(step);
      expect(ticks, greaterThan(paused));
      preview.toggle();
      await tester.pump();
      final stopped = ticks;
      await tester.pump(step);
      expect(ticks, stopped);
      await tester.pumpWidget(app(true));
      preview.toggle();
      player.toggleTrackStatus();
      await tester.pump();
      await tester.pump(step);
      expect(ticks, stopped);
    },
  );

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
    var opens = 0;
    Widget app(bool expanded) => MultiProvider(
      providers: [
        ChangeNotifierProvider<PlayerViewModel>.value(value: player),
        ChangeNotifierProvider<PlaylistViewModel>.value(value: lists),
        Provider<PlaybackRepository>.value(value: playback),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: PlayerScreen(
            isExpanded: expanded,
            onToggleExpanded: () {},
            onOpenPlayer: () => opens++,
          ),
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
    await tester.tap(find.byTooltip('Immersive player'));
    expect(opens, 1);
    await tester.pumpWidget(app(false));
    await tester.pumpAndSettle();
    expect(tester.getRect(panel), start);
    await tester.tap(find.byTooltip('Immersive player'));
    expect(opens, 2);
  });

  testWidgets('collapsed player grows on hover and still expands on tap', (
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
              onOpenPlayer: () {},
              onToggleExpanded: () => expanded = true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Expand player'), findsNothing);
    void expectPlayerHeight(double height) {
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
      expect(bounds.height, height);
    }

    expectPlayerHeight(76);
    final title = find.text('Song');
    final rest = tester.getCenter(title);
    final point = Offset(400, rest.dy);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(point);
    await tester.pumpAndSettle();
    expect(tester.getCenter(title).dy, rest.dy - 4);
    expectPlayerHeight(84);
    await tester.tapAt(point);
    expect(expanded, isTrue);
    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(tester.getCenter(title), rest);
    expectPlayerHeight(76);
  });

  testWidgets('home banner follows the selected light and dark palettes', (
    tester,
  ) async {
    for (final brightness in Brightness.values) {
      final colors = ColorScheme.fromSeed(
        seedColor: Colors.teal,
        brightness: brightness,
      );
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<PlayerViewModel>.value(value: _Player()),
            ChangeNotifierProvider<CollectionViewModel>.value(
              value: _Library(),
            ),
            ChangeNotifierProvider<PlaylistViewModel>.value(value: _Lists()),
          ],
          child: MaterialApp(
            theme: ThemeData(colorScheme: colors),
            home: Scaffold(
              body: HomeLanding(onNavigate: (_) {}, onPlaylist: (_) {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final title = find.text('TUNOMIZE');
      final banner = find
          .ancestor(of: title, matching: find.byType(AnimatedContainer))
          .first;
      final box =
          tester.widget<AnimatedContainer>(banner).decoration as BoxDecoration;
      expect(box.gradient!.colors.first, colors.primary);
      expect(box.gradient!.colors.last, colors.secondary);
      expect(tester.widget<Text>(title).style!.color, colors.onPrimary);
    }
  });

  testWidgets('home links and playback motion on a narrow screen', (
    tester,
  ) async {
    final player = _Player();
    final library = _Library();
    int? page, playlist;
    final lists = _Lists();
    final destinations = <(int, String)>[];
    Widget app(bool reduced) => MultiProvider(
      providers: [
        Provider<OpenCollection>.value(
          value: (tab, name) => destinations.add((tab, name)),
        ),
        ChangeNotifierProvider<PlayerViewModel>.value(value: player),
        ChangeNotifierProvider<CollectionViewModel>.value(value: library),
        ChangeNotifierProvider<PlaylistViewModel>.value(value: lists),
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
    expect(find.text('Last played playlist'), findsNothing);
    lists.lastPlayedPlaylist = lists.playlists.first;
    await tester.pumpWidget(app(false));
    expect(find.text('Last played playlist'), findsOneWidget);
    playlist = null;
    await tester.tap(find.text('Drive').first);
    expect(playlist, 1);
    lists.lastPlayedPlaylist = null;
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
    expect(find.textContaining('Genre of the day'), findsNothing);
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
    final bytes = await tester.runAsync(() => cover(const Color(0xff990022)));
    player.selectedAlbumCover.value = bytes;
    await tester.pumpAndSettle();
    final banner = find
        .ancestor(
          of: find.text('PAUSED'),
          matching: find.byType(AnimatedContainer),
        )
        .first;
    Color bannerColor() =>
        (tester.widget<AnimatedContainer>(banner).decoration as BoxDecoration)
            .gradient!
            .colors
            .first;
    for (var i = 0; i < 100 && bannerColor() != const Color(0xff990022); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    expect(bannerColor(), const Color(0xff990022));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    addTearDown(mouse.removePointer);
    Future<void> hoverAndClick(Finder target) async {
      final center = tester.getCenter(target);
      await mouse.moveTo(center);
      await tester.pumpAndSettle();
      expect(tester.getCenter(target).dy, lessThan(center.dy));
      await mouse.down(center);
      await tester.pump(const Duration(milliseconds: 120));
      await mouse.up();
      await mouse.moveTo(Offset.zero);
    }

    await hoverAndClick(find.text(library.tracks.first.title).first);
    await tester.pumpAndSettle();
    expect(find.text('NOW PLAYING'), findsOneWidget);
    await tester.tap(find.text('Pause'));
    await tester.pumpAndSettle();
    await hoverAndClick(find.byKey(ObjectKey(bytes)));
    await tester.pumpAndSettle();
    expect(find.text('NOW PLAYING'), findsOneWidget);
  });
}
