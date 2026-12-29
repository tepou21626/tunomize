import 'package:tunomize/domain/smart_shuffle.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tunomize/domain/models/smart_rule.dart';
import 'package:tunomize/ui/playlists/widgets/smart_dialog.dart';
import 'package:tunomize/ui/home/widgets/listening_stats.dart';
import 'package:tunomize/ui/home/widgets/discovery_screen.dart';
import 'package:tunomize/ui/core/track_artwork_widget.dart';
import 'package:tunomize/data/services/listening_log.dart';
import 'package:tunomize/data/services/database_service.dart';
import 'package:tunomize/ui/core/main_drawer.dart';
import 'package:tunomize/ui/player/widgets/queue_screen.dart';
import 'dart:typed_data';
import 'package:tunomize/ui/player/widgets/listening_screen.dart';
import 'package:tunomize/data/services/studio_preview.dart';
import 'cover_fixture.dart';
import 'package:tunomize/data/repositories/playback_repository.dart';

import 'package:flutter/gestures.dart';
import 'package:tunomize/ui/collection/widgets/collection_screen.dart';
import 'package:tunomize/ui/player/widgets/player_screen.dart';
import 'package:tunomize/ui/player/widgets/player_metadata.dart';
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
import 'package:tunomize/ui/core/song_row_content.dart';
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

class _Events extends Fake implements DatabaseService {
  @override
  Future<List<Map<String, Object?>>> playEvents() async => [];
}

class _Playback extends Fake implements PlaybackRepository {
  @override
  final currentTrack = ValueNotifier<Track?>(null);
  @override
  final recentlyPlayed = <String>[];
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
  final playCountRevision = ValueNotifier(0);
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
  @override
  List<Playlist> get userPlaylists => playlists;
}

class _Player extends Fake with ChangeNotifier implements PlayerViewModel {
  @override
  bool get isClip => false;
  @override
  void next() => skips++;
  int skips = 0;
  Duration? sought;
  @override
  void seekTo(Duration targetPosition) => sought = targetPosition;
  @override
  final ValueNotifier<Duration> activeTrackPosition = ValueNotifier(
    Duration.zero,
  );
  @override
  final ValueNotifier<Duration> activeTrackDuration = ValueNotifier(
    Duration.zero,
  );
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
  testWidgets('expanded sidebar shows one drop target per playlist', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(900, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final lists = _Lists()
      ..playlists.add(const Playlist(id: 2, name: 'Focus', trackPaths: []));
    await tester.pumpWidget(
      ChangeNotifierProvider<PlaylistViewModel>.value(
        value: lists,
        child: MaterialApp(
          home: Scaffold(
            body: MusicNavigation(
              sidebar: true,
              extended: true,
              selectedIndex: 0,
              onItemClicked: (_) {},
            ),
          ),
        ),
      ),
    );
    expect(find.text('Drop songs into playlists'), findsOneWidget);
    expect(find.text('Drive'), findsOneWidget);
    expect(find.text('Focus'), findsOneWidget);
    expect(find.byType(DragTarget<Track>), findsNWidgets(2));
  });
  testWidgets(
    'discovery shows artwork and plays the expanded mix on a narrow screen',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final library = _Library()
        ..tracks.add(
          Track(
            title: 'Orbit',
            artist: 'Band',
            path: 'a',
            duration: Duration.zero,
          ),
        );
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<DatabaseService>.value(value: _Events()),
            Provider<PlaybackRepository>.value(value: _Playback()),
            ChangeNotifierProvider<PlayerViewModel>.value(value: _Player()),
            ChangeNotifierProvider<CollectionViewModel>.value(value: library),
            ChangeNotifierProvider<PlaylistViewModel>.value(value: _Lists()),
          ],
          child: const MaterialApp(home: DiscoveryScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(MusicBackground), findsOneWidget);
      await tester.tap(find.text('Never played'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(ListTile),
          matching: find.byType(TrackArtworkWidget),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Orbit'));
      expect(library.queue, library.tracks);
    },
  );
  testWidgets('artist stays left on hover without an album', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: TargetPlatform.windows),
        home: Scaffold(
          body: SizedBox(
            width: 300,
            child: SongMetadata(
              track: Track(
                title: 'Song',
                artist: 'Band',
                path: 'song',
                duration: Duration.zero,
              ),
            ),
          ),
        ),
      ),
    );
    final artist = find.text('Band');
    final start = tester.getTopLeft(artist);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(400, 400));
    addTearDown(mouse.removePointer);
    await mouse.moveTo(start + const Offset(10, 8));
    await tester.pumpAndSettle();
    expect(find.byType(ShaderMask), findsWidgets);
    expect(tester.getTopLeft(artist).dx, closeTo(start.dx, 0.1));
  });

  testWidgets(
    'Windows card rows drag horizontally and leave the wheel to the page',
    (tester) async {
      final page = ScrollController();
      addTearDown(page.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              controller: page,
              children: [
                SizedBox(
                  height: 180,
                  child: HomeCardRow(
                    itemCount: 12,
                    itemBuilder: (_, i) =>
                        SizedBox(width: 124, child: Text('Card $i')),
                  ),
                ),
                const SizedBox(height: 1200),
              ],
            ),
          ),
        ),
      );
      final row = tester
          .widget<ListView>(find.byType(ListView).last)
          .controller!;
      Future<void> wheel(double dy) async {
        await tester.sendEventToBinding(
          PointerScrollEvent(
            position: const Offset(200, 80),
            scrollDelta: Offset(0, dy),
            kind: PointerDeviceKind.mouse,
          ),
        );
        await tester.pumpAndSettle();
      }

      await wheel(40);
      expect(row.offset, 0);
      expect(page.offset, 40);
      await tester.drag(
        find.byType(HomeCardRow),
        const Offset(-160, 0),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      final draggedOffset = row.offset;
      expect(draggedOffset, greaterThan(0));
      expect(page.offset, 40);
      await wheel(-40);
      expect(row.offset, draggedOffset);
      expect(page.offset, 0);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
  testWidgets(
    'player falls back on corrupt artwork and recovers on the next cover',
    (tester) async {
      final song = Track(
        title: 'Orbit',
        artist: 'Band',
        path: 'a',
        duration: Duration.zero,
      );
      Future<void> show(Uint8List bytes) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: PlayerCover(track: song, cover: bytes, size: 50),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await show(Uint8List(0));
      expect(find.byIcon(Icons.graphic_eq_rounded), findsOneWidget);
      await show(Uint8List.fromList([1, 2, 3, 4]));
      for (
        var i = 0;
        i < 100 && find.byIcon(Icons.graphic_eq_rounded).evaluate().isEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      expect(tester.takeException(), isNull);
      expect(find.byIcon(Icons.graphic_eq_rounded), findsOneWidget);
      final valid = await tester.runAsync(() => cover(Colors.blue));
      await show(valid!);
      expect(
        tester.widget<Image>(find.byType(Image)).image,
        MemoryImage(valid),
      );
      for (
        var i = 0;
        i < 100 && tester.widget<RawImage>(find.byType(RawImage)).image == null;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      expect(tester.widget<RawImage>(find.byType(RawImage)).image, isNotNull);
      expect(find.byIcon(Icons.graphic_eq_rounded), findsNothing);
    },
  );
  testWidgets('phone home shelves play picks and expose customization', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final library = _Library();
    for (var i = 0; i < 4; i++) {
      library.tracks.add(
        Track(
          title: 'Song $i',
          artist: 'Band',
          duration: Duration.zero,
          path: '$i',
        ),
      );
    }
    final lists = _Lists();
    lists.playlists[0] = const Playlist(
      id: 1,
      name: 'Drive',
      trackPaths: ['0', '1', '2', '3', 'missing'],
    );
    lists.playlists.add(
      const Playlist(id: 2, name: 'Duo', trackPaths: ['0', '1']),
    );
    var customized = false;
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<CollectionViewModel>.value(value: library),
          ChangeNotifierProvider<PlaylistViewModel>.value(value: lists),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: HomeLanding(
              order: const ['Daily picks', 'Recently added', 'Playlists'],
              onNavigate: (_) {},
              onPlaylist: (_) {},
              onCustomize: () => customized = true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Song 0').first);
    expect(library.queue, unorderedEquals(library.tracks));
    await tester.drag(find.byType(ListView).first, const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(find.text('4 songs'), findsOneWidget);
    expect(find.text('2 songs'), findsOneWidget);
    final covers = find.byWidgetPredicate(
      (widget) => widget is TrackArtworkWidget && widget.size == 62,
    );
    expect(covers, findsNWidgets(6));
    expect(
      tester.getCenter(covers.at(4)).dy,
      tester.getCenter(covers.at(5)).dy,
    );
    await tester.tap(find.text('Customize home'));
    expect(customized, isTrue);
  });
  testWidgets('mini player shows progress and responds to swipes', (
    tester,
  ) async {
    final player = _Player();
    player.selectedTrack.value = Track(
      title: 'Orbit',
      artist: 'Band',
      duration: const Duration(minutes: 2),
      path: 'a',
    );
    player.activeTrackDuration.value = const Duration(minutes: 2);
    player.activeTrackPosition.value = const Duration(seconds: 30);
    var opened = false;
    var expanded = false;
    await tester.pumpWidget(
      ChangeNotifierProvider<PlayerViewModel>.value(
        value: player,
        child: MaterialApp(
          home: Scaffold(
            body: PlayerScreen(
              isExpanded: false,
              onToggleExpanded: () => expanded = true,
              onOpenPlayer: () => opened = true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final slider = find.byType(Slider);
    expect(tester.widget<Slider>(slider).value, .25);
    await tester.tap(slider);
    expect(player.sought, const Duration(minutes: 1));
    await tester.drag(slider, const Offset(150, 0));
    expect(player.sought, greaterThan(const Duration(minutes: 1)));
    expect(player.skips, 0);
    expect(expanded, isFalse);
    player.activeTrackDuration.value = Duration.zero;
    await tester.pump();
    expect(tester.widget<Slider>(slider).onChanged, isNull);
    await tester.fling(
      find.byType(PlayerBackground),
      const Offset(-140, 0),
      900,
    );
    expect(player.skips, 1);
    await tester.fling(
      find.byType(PlayerBackground),
      const Offset(0, -140),
      900,
    );
    expect(opened, isTrue);
    expect(expanded, isFalse);
  });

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
    await tester.scrollUntilVisible(
      find.text('Genres').hitTestable(),
      120,
      scrollable: find.byType(Scrollable).first,
    );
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
      final artwork = await tester.runAsync(() => cover(Colors.blue));
      player.selectedAlbumCover.value = artwork!;
      await tester.pumpWidget(app(const ListeningScreen()));
      expect(find.image(MemoryImage(artwork)), findsOneWidget);
      final art = find.image(MemoryImage(artwork));
      final bounds = tester.getRect(art);
      expect(bounds.width, equals(bounds.height));
      expect(bounds.width, greaterThan(100));
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpAndSettle();
      final portrait = tester.getSize(art);
      expect(portrait.width, portrait.height);
      expect(portrait.width, greaterThan(200));
      await tester.binding.setSurfaceSize(null);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Synced lyrics'), findsOneWidget);
      await tester.tap(find.byTooltip('Equalizer'));
      await tester.pumpAndSettle();
      expect(find.byType(Slider), findsNWidgets(5));
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Play'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.getRect(art), bounds);
      expect(find.byTooltip('Pause'), findsOneWidget);
      await tester.tap(find.byTooltip('Visualizer'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      for (final name in ['Off', 'Wave', 'Bars', 'Dots', 'Waveform seek bar']) {
        expect(find.text(name), findsOneWidget);
      }
      await tester.tap(find.text('Wave'), warnIfMissed: false);
      // The loading indicator animates while the audio isolate runs.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      expect(find.text('Wave'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Visualizer'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text('Off'), warnIfMissed: false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.byTooltip('Pause'));
      await tester.pumpAndSettle();
      expect(tester.getRect(art), bounds);
      await tester.tap(find.byTooltip('Play'));
      var pinned = false;
      await tester.pumpWidget(
        app(ListeningScreen(onRestore: () {}, onPin: () => pinned = true)),
      );
      await tester.pumpAndSettle();
      expect(find.image(MemoryImage(artwork)), findsOneWidget);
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

  testWidgets('expanded controls stay grouped across widths and text scales', (
    tester,
  ) async {
    final player = _Player();
    player.selectedTrack.value = Track(
      title: 'Long song title for narrow devices',
      artist: 'An artist with a long name',
      path: 'sample',
      duration: const Duration(minutes: 4),
    );
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final width in [320.0, 360.0, 768.0, 1280.0]) {
      tester.view.physicalSize = Size(width, 720);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<PlaybackRepository>.value(value: _Playback()),
            ChangeNotifierProvider<PlayerViewModel>.value(value: player),
            ChangeNotifierProvider<PlaylistViewModel>.value(value: _Lists()),
          ],
          child: MaterialApp(
            theme: ThemeData(
              platform: width < 700
                  ? TargetPlatform.android
                  : TargetPlatform.windows,
            ),
            home: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(width == 320 ? 2 : 1),
                  disableAnimations: true,
                ),
                child: Scaffold(
                  body: PlayerScreen(
                    isExpanded: true,
                    onToggleExpanded: () {},
                    onOpenPlayer: () {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final center = tester.getCenter(find.byTooltip('Play'));
      expect(center.dx, closeTo(width / 2, 1));
      for (final label in ['Previous', 'Next']) {
        expect(tester.getCenter(find.byTooltip(label)).dy, center.dy);
      }
      expect(find.text('Smart Shuffle'), findsOneWidget);
    }
  });
  testWidgets('player stays still on hover and expands on tap', (tester) async {
    final player = _Player();
    player.selectedTrack.value = Track(
      title: 'Song',
      artist: 'Singer',
      path: 'a',
      duration: Duration.zero,
    );
    player.activeTrackDuration.value = const Duration(minutes: 3);
    player.activeTrackPosition.value = const Duration(seconds: 15);
    var expanded = false;
    await tester.pumpWidget(
      ChangeNotifierProvider<PlayerViewModel>.value(
        value: player,
        child: MaterialApp(
          theme: ThemeData(platform: TargetPlatform.windows),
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
      expect(bounds.bottomLeft, screen.bottomLeft + const Offset(10, -8));
      expect(bounds.bottomRight, screen.bottomRight + const Offset(-10, -8));
      expect(bounds.height, height);
    }

    expectPlayerHeight(85);
    final title = find.text('Song');
    final rest = tester.getCenter(title);
    final point = Offset(400, rest.dy);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    expect(find.text('0:15'), findsOneWidget);
    expect(find.text('3:00'), findsOneWidget);
    await mouse.moveTo(tester.getCenter(find.byType(Slider)));
    await tester.pumpAndSettle();
    expect(find.text('1:30'), findsNothing);
    expect(player.sought, isNull);
    final slider = find.byType(Slider);
    expect(
      SliderTheme.of(tester.element(slider)).showValueIndicator,
      ShowValueIndicator.onDrag,
    );
    final center = tester.getCenter(slider);
    await mouse.down(center - const Offset(80, 0));
    await mouse.moveTo(center);
    await tester.pump();
    expect(tester.widget<Slider>(slider).label, '1:30');
    await mouse.up();
    await tester.pumpAndSettle();
    await mouse.moveTo(point);
    await tester.pumpAndSettle();
    expect(find.text('1:30'), findsNothing);
    expect(tester.getCenter(title).dy, rest.dy);
    expectPlayerHeight(85);
    await tester.tapAt(point);
    expect(expanded, isTrue);
    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(tester.getCenter(title), rest);
    expectPlayerHeight(85);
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
    lists.lastPlayedPlaylist = const Playlist(
      id: 1,
      name: 'Drive',
      trackPaths: ['missing'],
    );
    await tester.pumpWidget(app(false));
    expect(find.text('Last played playlist'), findsOneWidget);
    expect(find.text('0 tracks'), findsOneWidget);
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
