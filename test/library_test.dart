import 'package:tunomize/data/repositories/playback_repository.dart';
import 'package:tunomize/ui/core/current_track_highlight.dart';
import 'package:tunomize/ui/core/track_search_dialog.dart';
import 'package:tunomize/domain/models/playlist.dart';
import 'package:tunomize/ui/core/track_selection.dart';
import 'package:tunomize/ui/core/overflow_label.dart';
import 'package:tunomize/data/services/options.dart';
import 'dart:io';
import 'package:tunomize/ui/collection/widgets/track_list_view.dart';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/core/track_list_item_widget.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'package:tunomize/ui/collection/widgets/collection_screen.dart';
import 'package:tunomize/ui/home/widgets/home_screen.dart';
import 'package:tunomize/ui/library_tools/batch_editor.dart';
import 'package:tunomize/ui/playlists/playlist_view_model.dart';

class _Library extends Fake with ChangeNotifier implements CollectionViewModel {
  @override
  bool get isInitialized => true;
  @override
  List<String> get artistNames => ['Avery Lane'];
  @override
  List<String> get albumNames => ['Low Tide'];
  @override
  final tracks = [
    for (final (i, title) in [
      'After Hours',
      'Blue Meridian',
      'City Lights',
      'Driftwood',
      'Echo Park',
      'First Light',
      'Glass Lake',
      'Horizon',
    ].indexed)
      Track(
        title: title,
        path: title,
        artist: ['Avery Lane', 'The Inlets', 'June North'][i % 3],
        album: ['Low Tide', 'Between Islands', 'In Transit'][i % 3],
        duration: Duration(seconds: 192 + i * 7),
        year: DateTime(2025 - i),
        addedAt: DateTime(2024, i == 3 ? 12 : i + 1),
        genres: [
          i.isEven ? 'Ambient' : 'Indie',
          ['Electronic', 'Pop', 'Acoustic'][i % 3],
        ],
      ),
  ];
  @override
  Future<Uint8List?> loadTrackArtwork(Track track) async => null;
}

class _Lists extends Fake with ChangeNotifier implements PlaylistViewModel {
  List<Track> liked = [];
  @override
  Future<void> likeTracks(List<Track> tracks) async {
    liked = tracks;
  }

  @override
  final playlists = <Playlist>[
    const Playlist(id: 1, name: 'Existing', trackPaths: []),
  ];
  @override
  List<Playlist> get userPlaylists => playlists;
  @override
  Future<void> create(String name) async {
    playlists.add(Playlist(id: 2, name: name, trackPaths: []));
    notifyListeners();
  }

  final added = <String, List<String>>{};
  @override
  Future<void> addTracks(Playlist playlist, List<Track> tracks) async {
    added[playlist.name] = tracks.map((t) => t.title).toList();
  }

  Track? toggled;
  @override
  Future<void> toggleLiked(Track track) async {
    toggled = track;
  }

  @override
  bool isLiked(Track track) =>
      track.title.startsWith('B') || track.title.startsWith('E');
}

class _Playback extends Fake implements PlaybackRepository {
  @override
  final status = ValueNotifier(TrackStatus.PAUSED);
  @override
  final currentTrack = ValueNotifier<Track?>(null);
}

void main() {
  testWidgets('global search clears filters and opens matching albums', (
    tester,
  ) async {
    int? tab;
    String? result;
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<CollectionViewModel>.value(value: _Library()),
          ChangeNotifierProvider<PlaylistViewModel>.value(value: _Lists()),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: TrackSearchDialog(
              playOnSelect: true,
              openCollection: (i, name) {
                tab = i;
                result = name;
              },
            ),
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'missing');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear filters'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'tide');
    await tester.pumpAndSettle();
    expect(find.text('Albums'), findsOneWidget);
    await tester.ensureVisible(find.text('Low Tide'));
    await tester.tap(find.text('Low Tide'));
    await tester.pumpAndSettle();
    expect(tab, 2);
    expect(result, 'Low Tide');
  });
  testWidgets('song filter scopes search to the selected metadata field', (
    tester,
  ) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<CollectionViewModel>.value(value: _Library()),
          ChangeNotifierProvider<PlaylistViewModel>.value(value: _Lists()),
        ],
        child: const MaterialApp(home: Scaffold(body: TrackListView())),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Filter songs'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Avery');
    await tester.tap(find.text('Title'));
    await tester.pumpAndSettle();
    expect(find.text('No matching songs'), findsOneWidget);
    await tester.tap(find.text('Artist'));
    await tester.pumpAndSettle();
    expect(find.text('After Hours'), findsOneWidget);
    expect(find.text('Blue Meridian'), findsNothing);
  });
  testWidgets('highlight follows current path and announces playback', (
    tester,
  ) async {
    final playback = _Playback();
    final tracks = _Library().tracks;
    await tester.pumpWidget(
      Provider<PlaybackRepository>.value(
        value: playback,
        child: MaterialApp(
          home: Column(
            children: [
              for (final track in tracks.take(2))
                CurrentTrackHighlight(
                  track: track,
                  child: ListTile(title: Text(track.title), onTap: () {}),
                ),
            ],
          ),
        ),
      ),
    );
    final highlighted = find.byWidgetPredicate(
      (w) =>
          w is DecoratedBox &&
          w.position == DecorationPosition.background &&
          w.decoration is BoxDecoration &&
          (w.decoration as BoxDecoration).gradient is LinearGradient,
    );
    expect(highlighted, findsNothing);
    for (final track in tracks.take(2)) {
      playback.currentTrack.value = track.clone();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 110));
      expect(highlighted, findsNWidgets(track == tracks.first ? 1 : 2));
      await tester.pumpAndSettle();
      expect(highlighted, findsOneWidget);
      expect(find.bySemanticsLabel('Current track, paused'), findsOneWidget);
      playback.status.value = TrackStatus.PLAYING;
      await tester.pump();
      expect(find.bySemanticsLabel('Now playing'), findsOneWidget);
      playback.status.value = TrackStatus.PAUSED;
      expect(
        find.descendant(of: highlighted, matching: find.byType(Material)),
        findsWidgets,
      );
      expect(
        find.descendant(of: highlighted, matching: find.text(track.title)),
        findsOneWidget,
      );
    }
    playback.currentTrack.value = null;
    await tester.pumpAndSettle();
    expect(highlighted, findsNothing);
  });
  testWidgets('add both selected songs to existing or new playlist', (
    tester,
  ) async {
    final lists = _Lists();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<CollectionViewModel>.value(value: _Library()),
          ChangeNotifierProvider<PlaylistViewModel>.value(value: lists),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: TrackSelection(
              child: Column(
                children: [
                  TrackListItemWidget(trackIndex: 0),
                  TrackListItemWidget(trackIndex: 1),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final name in ['Existing', 'New mix']) {
      await tester.longPress(find.text('After Hours'));
      await tester.pumpAndSettle();
      await tester.tapAt(tester.getCenter(find.text('Blue Meridian')));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add to playlist'));
      await tester.pumpAndSettle();
      if (name == 'Existing') {
        await tester.tap(find.text(name));
      } else {
        await tester.tap(find.text('+ Create playlist'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), name);
        await tester.tap(find.text('Create'));
      }
      await tester.pumpAndSettle();
      expect(lists.added[name], ['After Hours', 'Blue Meridian']);
      expect(find.byTooltip('Clear selection'), findsNothing);
    }
  });

  testWidgets(
    'long press selects and taps toggle without opening song details',
    (tester) async {
      final lists = _Lists();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<CollectionViewModel>.value(
              value: _Library(),
            ),
            ChangeNotifierProvider<PlaylistViewModel>.value(value: lists),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: TrackSelection(
                child: Column(
                  children: [
                    TrackListItemWidget(trackIndex: 0),
                    TrackListItemWidget(trackIndex: 1),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.longPress(find.text('After Hours'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Add to playlist'), findsOneWidget);
      await tester.tapAt(tester.getCenter(find.text('Blue Meridian')));
      await tester.pumpAndSettle();
      expect(find.text('2'), findsOneWidget);
      await tester.tap(find.byTooltip('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.tapAt(tester.getCenter(find.text('After Hours')));
      await tester.pumpAndSettle();
      expect(find.text('1'), findsOneWidget);
      await tester.tap(find.byTooltip('Like selected songs'));
      await tester.pumpAndSettle();
      expect(lists.liked.single.title, 'Blue Meridian');
      expect(find.byTooltip('Clear selection'), findsNothing);
    },
  );
  testWidgets('long labels slide only when enabled', (tester) async {
    const label = 'A very long track title';
    addTearDown(() => options.values.remove(Option.slideText));
    Widget app() => MaterialApp(
      home: Center(child: SizedBox(width: 80, child: OverflowLabel(label))),
    );
    await tester.pumpWidget(app());
    expect(
      tester.widget<Text>(find.text(label)).overflow,
      TextOverflow.ellipsis,
    );
    options.values[Option.slideText] = 1;
    await tester.pumpWidget(app());
    final start = tester.getTopLeft(find.text(label));
    await tester.pump(const Duration(seconds: 3));
    expect(tester.getTopLeft(find.text(label)).dx, lessThan(start.dx));
  });

  testWidgets(
    'batch editing keeps filtered selections and cancels before writing',
    (tester) async {
      final library = _Library();
      await tester.pumpWidget(
        ChangeNotifierProvider<CollectionViewModel>.value(
          value: library,
          child: const MaterialApp(home: BatchEditor()),
        ),
      );
      await tester.enterText(find.byType(TextField), 'avery lane');
      await tester.pump();
      await tester.tap(find.text('Select matches'));
      await tester.pump();
      await tester.enterText(find.byType(TextField), '');
      await tester.pump();
      await tester.tap(find.text('Edit selected (3)'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Album'),
        'New record',
      );
      await tester.pump();
      await tester.tap(find.text('Review changes'));
      await tester.pumpAndSettle();
      expect(find.text('Update 3 MP3 files?'), findsOneWidget);
      expect(find.textContaining('Low Tide → New record'), findsWidgets);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(library.tracks.first.album, 'Low Tide');
      expect(find.text('Edit selected (3)'), findsOneWidget);
      await tester.tap(find.text('Add tags'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, 'Genres'), findsNothing);
      await tester.enterText(
        find.widgetWithText(TextField, 'Add tags'),
        'Ambient',
      );
      await tester.pump();
      await tester.tap(find.text('Review changes'));
      await tester.pumpAndSettle();
      expect(find.text('Update 3 songs?'), findsOneWidget);
      expect(find.text('Tags are saved in this library only.'), findsOneWidget);
    },
  );
  testWidgets('song actions use buttons instead of horizontal swipes', (
    tester,
  ) async {
    final lists = _Lists();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<CollectionViewModel>.value(value: _Library()),
          ChangeNotifierProvider<PlaylistViewModel>.value(value: lists),
        ],
        child: const MaterialApp(
          home: Scaffold(body: TrackListItemWidget(trackIndex: 0)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final row = find.byType(TrackListItemWidget);
    expect(find.byType(Dismissible), findsNothing);
    await tester.drag(row, const Offset(350, 0));
    await tester.pumpAndSettle();
    expect(lists.toggled, isNull);
    await tester.drag(row, const Offset(-350, 0));
    await tester.pumpAndSettle();
    expect(find.text('Add to queue'), findsNothing);
    expect(find.text('Add to playlist'), findsNothing);
    await tester.tap(find.byTooltip('Like song').first);
    await tester.pumpAndSettle();
    expect(lists.toggled?.title, 'After Hours');
    await tester.tap(find.byTooltip('Track options').first);
    await tester.pumpAndSettle();
    expect(find.text('Add to queue'), findsOneWidget);
    expect(find.text('Add to playlist'), findsOneWidget);
  });

  testWidgets('Songs menu changes order and shows release years', (
    tester,
  ) async {
    const capture = bool.fromEnvironment('CAPTURE');
    if (capture) {
      await tester.runAsync(() async {
        for (final (name, path) in [
          ('Segoe', 'C:/Windows/Fonts/segoeui.ttf'),
          (
            'MaterialIcons',
            'build/unit_test_assets/fonts/MaterialIcons-Regular.otf',
          ),
        ]) {
          await (FontLoader(name)
                ..addFont(File(path).readAsBytes().then(ByteData.sublistView)))
              .load();
        }
      });
    }
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 768);
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    Future<void> show(int tab) async {
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<CollectionViewModel>.value(
              value: _Library(),
            ),
            ChangeNotifierProvider<PlaylistViewModel>.value(value: _Lists()),
          ],
          child: RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              builder: (context, child) => ColoredBox(
                color: Theme.of(context).colorScheme.surface,
                child: child!,
              ),
              theme:
                  appTheme(
                    Colors.deepPurple,
                    tab == 0 ? Brightness.light : Brightness.dark,
                  ).copyWith(
                    textTheme: ThemeData(
                      brightness: tab == 0 ? Brightness.light : Brightness.dark,
                    ).textTheme.apply(fontFamily: 'Segoe'),
                  ),
              home: CollectionScreen(
                key: ValueKey(tab),
                tab: tab,
                initialGenre: 'Ambient',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> shot(String name) async {
      if (capture) {
        await tester.runAsync(() async {
          final image =
              await (key.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 2);
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          const directory = String.fromEnvironment(
            'CAPTURE_DIR',
            defaultValue: 'docs',
          );
          await File(
            '$directory/$name.png',
          ).writeAsBytes(data!.buffer.asUint8List());
          image.dispose();
        });
      }
    }

    await show(0);
    expect(find.text('After Hours'), findsOneWidget);
    await tester.tap(find.text('Alphabetical'));
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(find.text('Year')));
    await tester.pumpAndSettle();
    expect(find.textContaining('2018 · The Inlets'), findsOneWidget);
    await shot('songs');
    await tester.tap(find.text('Year'));
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(find.text('Last added')));
    await tester.pumpAndSettle();
    expect(find.textContaining('2018'), findsNothing);
    expect(
      tester.getTopLeft(find.text('Driftwood')).dy,
      lessThan(tester.getTopLeft(find.text('Horizon')).dy),
    );
    if (capture) {
      await show(3);
      await shot('genres');
    }
  });
}
