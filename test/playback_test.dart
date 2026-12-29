import 'dart:ui' show PointerDeviceKind, Size;
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:tunomize/data/repositories/albums_repository.dart';
import 'package:tunomize/domain/models/album.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tunomize/ui/player/widgets/clips_dialog.dart';
import 'package:tunomize/ui/player/widgets/player_screen.dart';
import 'package:material_ui/material_ui.dart'
    show
        Colors,
        MaterialApp,
        Scaffold,
        Dismissible,
        Offset,
        Icons,
        SizedBox,
        InkWell,
        TextFormField;
import 'package:provider/provider.dart';
import 'package:tunomize/ui/player/widgets/queue_screen.dart';
import 'package:tunomize/ui/core/desktop_hover.dart';
import 'package:tunomize/ui/settings/widgets/extra_settings.dart';
import 'package:tunomize/data/services/options.dart';
import 'dart:math';
import 'package:tunomize/domain/smart_shuffle.dart';
import 'dart:async';
import 'dart:io';
import 'package:audio_service/audio_service.dart';
import 'package:tunomize/data/services/playback_handler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunomize/ui/home/widgets/home_screen.dart' show appTheme;
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:tunomize/data/repositories/playback_repository.dart';
import 'package:tunomize/data/repositories/playlists_repository.dart';
import 'package:tunomize/data/repositories/tracks_repository.dart';
import 'package:tunomize/data/services/file_service.dart';
import 'package:tunomize/data/services/music_player_service.dart';
import 'package:tunomize/data/services/storage_service.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/player/player_view_model.dart';

class _Player extends Fake implements MusicPlayerService {
  double volume = 1;
  @override
  Future<void> setVolume(double value) async {
    volume = value;
  }

  final positions = StreamController<Duration>.broadcast(sync: true);
  Duration? blended;
  bool failBlend = false;
  late void Function(Duration, Duration?) handoff;
  @override
  void cancelBlend() {}
  @override
  Future<Duration?> blend(
    Track track,
    Duration overlap, {
    required void Function(Duration, Duration?) onHandoff,
  }) async {
    handoff = onHandoff;
    blended = overlap;
    if (failBlend) throw StateError('Unavailable second player');
    return track.duration;
  }

  final events = StreamController<PlayerState>.broadcast(sync: true);
  final stopped = Completer<void>();
  Duration? position;
  int starts = 0;
  @override
  Stream<PlayerState> get playerStateStream => events.stream;
  @override
  Stream<Duration> get positionStream => positions.stream;
  @override
  Stream<Duration?> get durationStream => const Stream.empty();
  @override
  Future<Duration?> selectTrack(Track track) async => track.duration;
  @override
  Future<void> adjustPosition(Duration? target) async {
    position = target;
    events.add(PlayerState(false, ProcessingState.ready));
  }

  @override
  Future<void> play() {
    starts++;
    events.add(PlayerState(true, ProcessingState.ready));
    return stopped.future;
  }

  @override
  Future<void> pause() async {
    events.add(
      PlayerState(
        false,
        position == const Duration(minutes: 1)
            ? ProcessingState.completed
            : ProcessingState.ready,
      ),
    );
  }
}

class _Storage extends Fake implements StorageService {
  int saves = 0;
  Map<String, dynamic>? state;
  @override
  Future<Map<String, dynamic>?> loadPlaybackState() async =>
      state ??
      {
        'queuePaths': ['a'],
        'positionMilliseconds': 60000,
      };
  @override
  void saveSelectedTrack(Track track) {}
  @override
  Future<void> savePlaybackState({
    required List<String> queuePaths,
    required int currentIndex,
    required int positionMilliseconds,
    required double volume,
    bool repeat = false,
    List<int>? sourceOrder,
    String shuffleMode = 'random',
    List<String> recentPlays = const [],
  }) async {
    saves++;
  }
}

class _Files extends Fake implements FileService {
  Uint8List? embedded;
  @override
  Future<Uint8List?> loadEmbeddedAlbumCover(String path) async => embedded;
}

class _Albums extends Fake implements AlbumsRepository {
  @override
  Album? albumByName(String name) =>
      name == 'Record' ? Album(name: name, songs: []) : null;

  @override
  Future<Uint8List?> artworkForTrack(
    Track track, {
    bool embeddedOnly = false,
  }) async => Uint8List.fromList([1]);
}

class _Tracks extends Fake implements TracksRepository {
  @override
  final isInit = ValueNotifier(true);
  @override
  List<Track> get tracks => [];
  int plays = 0;
  @override
  Future<void> recordTrackPlayed(Track track) async {
    plays++;
  }
}

class _Playlists extends Fake implements PlaylistsRepository {
  @override
  bool isLiked(Track track) => track.path == 'a';
  @override
  Future<void> refreshMostPlayed() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final track = Track(
    title: 'A',
    artist: 'B',
    path: 'a',
    duration: const Duration(minutes: 1),
  );
  late _Player player;
  late _Files files;
  late _Tracks library;
  late _Storage storage;
  late PlaybackRepository repo;
  late PlayerViewModel vm;
  setUp(() {
    player = _Player();
    repo = PlaybackRepository(
      albumsRepository: _Albums(),
      fileService: files = _Files(),
      musicPlayerService: player,
      storageService: storage = _Storage(),
      tracksRepository: library = _Tracks(),
      playlistsRepository: _Playlists(),
    );
    vm = PlayerViewModel(playbackRepository: repo);
    addTearDown(() async {
      vm.dispose();
      player.stopped.complete();
      await player.events.close();
      await player.positions.close();
    });
  });

  tearDown(() => options.values.clear());
  for (final embedded in [false, true]) {
    test(
      embedded
          ? 'playback prefers embedded art'
          : 'playback falls back to album art',
      () async {
        if (embedded) files.embedded = Uint8List.fromList([2]);
        await repo.setQueue([
          Track(
            title: 'A',
            artist: 'B',
            album: 'Record',
            path: 'a',
            duration: track.duration,
          ),
        ]);
        await Future<void>.delayed(Duration.zero);
        expect(vm.selectedAlbumCover.value, [embedded ? 2 : 1]);
      },
    );
  }
  testWidgets('instant clip can be named and added to a clip playlist', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await repo.setQueue([track]);
    repo.seek(const Duration(seconds: 20));
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<TracksRepository>.value(value: library),
          Provider<PlaybackRepository>.value(value: repo),
        ],
        child: const MaterialApp(home: Scaffold(body: ClipsScreen())),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save last 15s'));
    await tester.pumpAndSettle();
    expect(find.textContaining('0:05.0 – 0:20.0'), findsOneWidget);
    await tester.tap(find.byTooltip('Show menu').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Name, tags & effects'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Solo');
    await tester.enterText(find.byType(TextFormField).last, 'Road trip');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Solo'), findsOneWidget);
    await tester.tap(find.textContaining('All clips'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Playlist · Road trip'));
    await tester.pumpAndSettle();
    expect(find.text('Solo'), findsOneWidget);
    await tester.tap(find.byTooltip('Discover clips'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clip Radio'));
    await tester.pumpAndSettle();
    expect(repo.queue.length, 2);
  });
  testWidgets(
    'player markers show overlapping clips, queue and play exact ranges',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'likedClips.v1': <String>[
          '["b",0,1000]',
          '["a",6000,12000]',
          '["a",3000,8000]',
        ],
      });
      await repo.setQueue([track]);
      await tester.pumpWidget(
        Provider<PlaybackRepository>.value(
          value: repo,
          child: const MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 320,
                child: ClipMarkers(
                  path: 'a',
                  total: 60000,
                  child: SizedBox(height: 24, width: 320),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Open clip 0:03.0 – 0:08.0'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Add clip to queue'), findsNWidgets(2));
      await tester.tap(find.byTooltip('Add clip to queue').last);
      await tester.pumpAndSettle();
      expect(repo.queue.length, 2);
      expect(repo.currentClip, isNull);
      await tester.tap(find.byTooltip('Clips from this song'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('0:03.0 – 0:08.0'));
      await tester.pumpAndSettle();
      expect(repo.currentClip, (path: 'a', start: 3000, end: 8000));
    },
  );

  testWidgets(
    'clip editor only lists this song and retains other saved clips',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'likedClips.v1': <String>[
          '["b",0,1000]',
          '["a",6000,12000]',
          '["a",3000,5000]',
        ],
      });
      await repo.setQueue([track]);
      await tester.pumpWidget(
        Provider<PlaybackRepository>.value(
          value: repo,
          child: const MaterialApp(home: Scaffold()),
        ),
      );
      unawaited(showClips(tester.element(find.byType(Scaffold))));
      await tester.pumpAndSettle();
      expect(find.text('Clips from this song'), findsOneWidget);
      expect(find.byTooltip('Remove clip'), findsNWidgets(2));
      final first = find.byTooltip('Remove clip').first;
      await tester.ensureVisible(first);
      await tester.pumpAndSettle();
      await tester.tap(first);
      await tester.pumpAndSettle();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList('likedClips.v1'), [
        '["b",0,1000]',
        '["a",6000,12000]',
      ]);
      await tester.ensureVisible(find.text('Play all clips'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Play all clips'));
      await tester.pumpAndSettle();
      expect(repo.queue.length, 1);
      expect(repo.currentClip, (path: 'a', start: 6000, end: 12000));
    },
  );
  testWidgets('Clips skips missing songs and plays saved ranges', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues({
      'likedClips.v1': <String>['["missing",0,1000]', '["a",3000,8000]'],
    });
    await repo.setQueue([track]);
    await tester.pumpWidget(
      Provider<TracksRepository>.value(
        value: library,
        child: Provider<PlaybackRepository>.value(
          value: repo,
          child: const MaterialApp(home: Scaffold(body: ClipsScreen())),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Unavailable'), findsOneWidget);
    expect(find.textContaining('0:03.0 – 0:08.0'), findsOneWidget);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    for (final (target, cursor) in [
      ('Save last 15s', SystemMouseCursors.click),
      ('Discover', SystemMouseCursors.click),
      ('All clips', SystemMouseCursors.click),
      ('Smart shuffle', SystemMouseCursors.click),
      ('Medley', SystemMouseCursors.click),
      ('Unavailable', SystemMouseCursors.basic),
      ('0:03.0 – 0:08.0', SystemMouseCursors.click),
    ]) {
      await mouse.moveTo(tester.getCenter(find.textContaining(target)));
      await tester.pumpAndSettle();
      expect(tester.binding.mouseTracker.debugDeviceActiveCursor(1), cursor);
    }
    await tester.tap(find.text('Play all'));
    await tester.pumpAndSettle();
    expect(repo.currentClip, (path: 'a', start: 3000, end: 8000));
  });

  testWidgets('save loop markers, reopen and remove a clip', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await repo.setQueue([track]);
    repo.loop.value = (const Duration(seconds: 3), const Duration(seconds: 8));
    await tester.pumpWidget(
      Provider<TracksRepository>.value(
        value: library,
        child: Provider<PlaybackRepository>.value(
          value: repo,
          child: const MaterialApp(home: Scaffold(body: ClipsScreen())),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('No saved clips'), findsOneWidget);
    await tester.tap(find.byTooltip('Manage clips'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save clip'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    repo.loop.value = null;
    expect(find.text('Play all'), findsOneWidget);
    await tester.tap(find.byTooltip('Manage clips'));
    await tester.pumpAndSettle();
    expect(find.textContaining('0:03.0 – 0:08.0'), findsNWidgets(2));
    await tester.ensureVisible(find.byTooltip('Remove clip'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Remove clip'));
    await tester.pumpAndSettle();
    expect(find.text('Play all clips'), findsNothing);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No saved clips'), findsOneWidget);
    expect(repo.currentTrack.value?.path, track.path);
  });
  testWidgets('docked queue menu only responds near the label and arrow', (
    tester,
  ) async {
    await repo.setQueue([track]);
    await tester.pumpWidget(
      Provider<PlaybackRepository>.value(
        value: repo,
        child: const MaterialApp(
          home: Scaffold(body: SizedBox(width: 370, child: QueueScreen())),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final arrow = find.byIcon(Icons.expand_more).hitTestable();
    final hover = find.ancestor(of: arrow, matching: find.byType(DesktopHover));
    final menu = find.descendant(of: hover, matching: find.byType(InkWell));
    expect(tester.widget<InkWell>(menu).onTap, isNotNull);
    expect(tester.widget<InkWell>(menu).mouseCursor, SystemMouseCursors.click);
    expect(
      tester.getTopLeft(find.text('Play queue')).dx,
      tester.getTopLeft(find.text('Track 1 of 1')).dx,
    );
    final bounds = tester.getRect(hover);
    expect(bounds.contains(tester.getCenter(arrow)), isTrue);
    expect(bounds.right - tester.getTopRight(arrow).dx, lessThan(12));
  });

  test('selecting another row only republishes a changed queue', () async {
    final b = track.clone()..path = 'b';
    await repo.setQueue([track, b]);
    final revision = repo.queueChanged.value;
    final saves = storage.saves;

    await repo.setQueue([track, b], startIndex: 1);
    expect(storage.saves, saves + 1);
    expect(repo.currentIndex.value, 1);
    expect(repo.currentTrack.value?.path, 'b');
    expect(repo.queueChanged.value, revision);

    await repo.setQueue([b, track]);
    expect(repo.queueChanged.value, revision + 1);
    expect(repo.queue, [b, track]);
  });

  testWidgets('queue drag preserves subtitle style through overlay and drop', (
    tester,
  ) async {
    final b = track.clone()..path = 'b';
    final c = track.clone()..path = 'c';
    await repo.setQueue([track, b, c]);
    await tester.pumpWidget(
      Provider<PlaybackRepository>.value(
        value: repo,
        child: MaterialApp(
          theme: appTheme(Colors.orange, Brightness.dark),
          home: const Scaffold(body: QueueScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final handles = find.byIcon(Icons.drag_handle);
    final delta =
        tester.getCenter(handles.at(1)) - tester.getCenter(handles.last);
    await tester.timedDrag(
      handles.last,
      delta,
      const Duration(milliseconds: 600),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(repo.queue.map((song) => song.path), [track.path, c.path, b.path]);
  });

  testWidgets('queue swipe and undo preserve the current song', (tester) async {
    final b = track.clone()..path = 'b';
    await repo.setQueue([track, b]);
    await tester.pumpWidget(
      Provider<PlaybackRepository>.value(
        value: repo,
        child: const MaterialApp(home: Scaffold(body: QueueScreen())),
      ),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(Dismissible).last, const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(repo.queue, [track]);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(repo.queue, [track, b]);
    expect(repo.currentIndex.value, 0);
    await tester.tap(find.text('Smart Shuffle'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discovery'));
    await tester.pumpAndSettle();
    expect(repo.shuffleMode.value, ShuffleMode.discovery);
    expect(find.text('Discovery'), findsOneWidget);
  });
  test('undo restores shuffled slots and ignores later edits', () async {
    final b = track.clone()..path = 'b';
    final songs = [track, b, track];
    await repo.setQueue(songs, startIndex: 1);
    repo.selectShuffleMode(ShuffleMode.balanced);
    final undo = repo.removeWithUndo(1);
    undo();
    undo();
    repo.toggleShuffle();
    expect(repo.queue, orderedEquals(songs));
    expect(repo.currentIndex.value, 1);
    final stale = repo.removeWithUndo(0);
    await repo.enqueue(b);
    stale();
    expect(repo.queue, orderedEquals([b, track, b]));
    expect(repo.currentIndex.value, 0);
  });
  test('finite loops give way to a queued song', () async {
    const c = (path: 'a', start: 3000, end: 6000);
    await repo.playClips([(track, c)], plays: 2);
    await repo.enqueue(track);
    player.positions.add(const Duration(seconds: 6));
    expect(player.position, const Duration(seconds: 3));
    player.positions.add(const Duration(seconds: 6));
    await Future<void>.delayed(Duration.zero);
    expect(repo.currentIndex.value, 1);
    expect(repo.currentClip, isNull);
  });
  testWidgets(
    'song title continues a clip at its source time without restarting',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await repo.playClips([
        (track, (path: 'a', start: 23000, end: 38000)),
      ], plays: 0);
      player.positions.add(const Duration(milliseconds: 30250));
      final starts = player.starts;
      expect(vm.activeTrackPosition.value, const Duration(milliseconds: 7250));
      expect(vm.activeTrackDuration.value, const Duration(seconds: 15));
      await tester.pumpWidget(
        ChangeNotifierProvider<PlayerViewModel>.value(
          value: vm,
          child: MaterialApp(
            home: Scaffold(
              body: PlayerScreen(
                isExpanded: false,
                onToggleExpanded: () {},
                onOpenPlayer: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Continue full song'), findsOneWidget);
      await tester.tap(find.text(track.title));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Continue full song'), findsNothing);
      expect(repo.currentClip, isNull);
      expect(vm.activeTrackPosition.value, const Duration(milliseconds: 30250));
      expect(vm.activeTrackDuration.value, track.duration);
      expect(player.starts, starts);
      player.positions.add(const Duration(seconds: 39));
      expect(repo.status.value, TrackStatus.PLAYING);
      await tester.pumpWidget(const SizedBox());
    },
  );
  test('continuing keeps the source position and releases bounds', () async {
    await repo.playClips([
      (track, (path: 'a', start: 3000, end: 6000)),
    ], plays: 0);
    repo.seek(const Duration(seconds: 4));
    repo.continueSong();
    expect(repo.currentClip, isNull);
    expect(vm.activeTrackPosition.value, const Duration(seconds: 4));
    repo.seek(const Duration(seconds: 12));
    expect(player.position, const Duration(seconds: 12));
  });
  test('radio supplies another clip and ends on queue replacement', () async {
    final item = (track, (path: 'a', start: 3000, end: 6000));
    await repo.playClips([item], radio: () => item);
    expect(repo.queue.length, 2);
    await repo.playAtIndex(1);
    expect(repo.queue.length, 3);
    await repo.setQueue([track]);
    expect(repo.queue.length, 1);
  });
  test('clips of the same song advance independently', () async {
    await repo.playClips([
      (track, (path: 'a', start: 3000, end: 6000)),
      (track, (path: 'a', start: 9000, end: 12000)),
    ]);
    expect(player.position, const Duration(seconds: 3));
    expect(vm.activeTrackPosition.value, Duration.zero);
    expect(vm.activeTrackDuration.value, const Duration(seconds: 3));
    vm.seekTo(const Duration(milliseconds: 1500));
    expect(player.position, const Duration(milliseconds: 4500));
    expect(vm.activeTrackPosition.value, const Duration(milliseconds: 1500));
    expect(vm.sourcePosition.value, player.position);
    player.positions.add(const Duration(seconds: 6));
    await Future<void>.delayed(Duration.zero);
    expect(player.position, const Duration(seconds: 9));
    expect(vm.activeTrackPosition.value, Duration.zero);
    player.positions.add(const Duration(seconds: 12));
    expect(vm.activeTrackPosition.value, vm.activeTrackDuration.value);
    expect(repo.status.value, TrackStatus.PAUSED);
    repo.seek(Duration.zero);
    expect(player.position, const Duration(seconds: 9));
    await repo.setQueue([track]);
    expect(repo.currentClip, isNull);
    vm.seekTo(const Duration(seconds: 2));
    expect(player.position, const Duration(seconds: 2));
  });
  test('loop seeks to A and sleep prevents queue advance', () async {
    await repo.setQueue([track, track.clone()..path = 'other']);
    repo.loop.value = (const Duration(seconds: 3), const Duration(seconds: 7));
    player.positions.add(const Duration(seconds: 8));
    expect(player.position, const Duration(seconds: 3));
    repo.setSleep(end: SleepEnd.song);
    expect(repo.loop.value, isNull);
    player.events.add(PlayerState(true, ProcessingState.completed));
    await Future<void>.delayed(Duration.zero);
    expect(repo.currentIndex.value, 0);
    expect(repo.stopAfter.value, isNull);
  });
  test('manual volume cannot exceed unity', () {
    repo.setVolume(1.2);
    expect(player.volume, 1);
    expect(repo.currentVolume.value, 1);
    repo.setVolume(-1);
    expect(player.volume, 0);
  });
  test('Cache usage scales with at most four digits', () {
    expect(cacheSizeLabel(1023), '1023 B');
    expect(cacheSizeLabel(1048576), '1.0 MB');
    expect(cacheSizeLabel(1073741824), '1.0 GB');
    expect(cacheSizeLabel(1023 * 1024), '1023 KB');
  });
  test(
    'disabled resume ignores saved queue and stops writing snapshots',
    () async {
      options.values[Option.resume] = 0;
      await repo.restoreLastTrack([track]);
      expect(repo.queue, isEmpty);
      await repo.setQueue([track]);
      await repo.savePlaybackState();
      expect(storage.saves, 0);
      expect(library.plays, 1);
    },
  );
  test('private playback skips counts and playback snapshots', () async {
    options.values[Option.private] = 1;
    await repo.setQueue([track]);
    await repo.savePlaybackState();
    expect(player.starts, 1);
    expect(storage.saves, 0);
    expect(library.plays, 0);
  });
  test(
    'enqueue starts paused and appends through shuffle without restarting',
    () async {
      await repo.enqueue(track);
      expect(player.starts, 0);
      expect(repo.currentTrack.value?.path, 'a');
      final b = track.clone()..path = 'b';
      await repo.enqueue(b);
      repo.toggleShuffle();
      await repo.enqueue(track);
      repo.toggleShuffle();
      expect(repo.queue, [track, b, track]);
      expect(player.starts, 0);
    },
  );

  test(
    'mode changes keep the same occurrence and restore source order',
    () async {
      final songs = [
        track,
        track.clone()..path = 'b',
        track,
        track.clone()..path = 'c',
      ];
      await repo.setQueue(songs, startIndex: 2);
      final starts = player.starts;
      for (final mode in ShuffleMode.values) {
        repo.selectShuffleMode(mode);
        expect(repo.queue, unorderedEquals(songs));
        expect(repo.queue.first, same(track));
        expect(repo.currentIndex.value, 0);
      }
      repo.toggleShuffle();
      expect(repo.currentIndex.value, 2);
      expect(repo.queue, orderedEquals(songs));
      expect(player.starts, starts);
      expect(repo.shuffleMode.value, ShuffleMode.fresh);
    },
  );

  test('balanced separates artists and fresh defers recent plays', () {
    final b = track.clone()
      ..artist = 'X'
      ..path = 'b';
    final c = b.clone()..path = 'c';
    List<int> order(ShuffleMode mode) => shuffleSlots(
      [track, b, track, c],
      mode,
      current: 0,
      isLiked: (_) => false,
      recent: ['a', 'b'],
      random: Random(1),
    );
    expect(order(ShuffleMode.balanced)[2], 2);
    expect(order(ShuffleMode.fresh), [0, 3, 2, 1]);
  });

  test(
    'weighted modes favor likes or lower counts without excluding songs',
    () {
      final songs = [
        track,
        track.clone()
          ..path = 'b'
          ..playCount = 99,
      ];
      for (final mode in [ShuffleMode.discovery, ShuffleMode.favorites]) {
        final rng = Random(42);
        int first = 0;
        for (var i = 0; i < 500; i++) {
          final slots = shuffleSlots(
            songs,
            mode,
            isLiked: (t) => t.path == 'b',
            recent: [],
            random: rng,
          );
          if (slots.first == (mode == ShuffleMode.discovery ? 0 : 1)) first++;
        }
        expect(first, inInclusiveRange(320, 495));
      }
    },
  );
  test(
    'collection playback explicitly selects shuffled or ordered playback',
    () async {
      final songs = [
        track,
        track.clone()..path = 'b',
        track.clone()..path = 'c',
      ];
      await repo.setQueue(songs, shuffled: true);
      expect(repo.shuffle.value, isTrue);
      expect(repo.queue, unorderedEquals(songs));
      expect(repo.currentTrack.value?.path, repo.queue.first.path);
      repo.toggleShuffle();
      expect(repo.queue, orderedEquals(songs));
      repo.toggleShuffle();
      await repo.setQueue(songs, shuffled: false);
      expect(repo.shuffle.value, isFalse);
      expect(repo.currentTrack.value?.path, songs.first.path);
      expect(repo.queue, orderedEquals(songs));
    },
  );

  test(
    'queue edits preserve playback and shuffle restores source order',
    () async {
      final b = track.clone()..path = 'b';
      final c = track.clone()..path = 'c';
      await repo.setQueue([track, b, c], startIndex: 1);
      repo.moveTrack(0, 2);
      expect(repo.currentIndex.value, 0);
      repo.moveTrack(0, 1);
      repo.toggleShuffle();
      expect(repo.queue.first.path, 'b');
      repo.toggleShuffle();
      expect(repo.queue.map((t) => t.path), ['c', 'b', 'a']);
      repo.removeTrack(0);
      expect(repo.currentIndex.value, 0);
      expect(player.starts, 1);
      repo.pause();
      repo.removeTrack(0);
      await Future<void>.delayed(Duration.zero);
      expect(repo.currentTrack.value?.path, 'a');
      expect(player.starts, 1);
      repo.removeTrack(0);
      expect(repo.currentTrack.value, isNull);
      expect(repo.queue, isEmpty);
    },
  );

  test('restores shuffled queue and repeat without autoplay', () async {
    final b = track.clone()..path = 'b';
    final storage = _Storage();
    final restored = PlaybackRepository(
      albumsRepository: _Albums(),
      fileService: _Files(),
      musicPlayerService: player,
      storageService: storage,
      tracksRepository: _Tracks(),
      playlistsRepository: _Playlists(),
    );
    storage.state = {
      'queuePaths': ['b', 'a'],
      'sourceOrder': [1, 0],
      'shuffleMode': 'fresh',
      'recentPlays': ['a'],
      'repeat': true,
    };
    await restored.restoreLastTrack([track, b]);
    expect(restored.shuffleMode.value, ShuffleMode.fresh);
    expect(restored.repeat.value, isTrue);
    expect(restored.shuffle.value, isTrue);
    expect(restored.currentTrack.value?.path, 'b');
    restored.toggleShuffle();
    expect(restored.currentIndex.value, 1);
    expect(player.starts, 0);
  });

  test('crossfade keeps outgoing metadata until playback hands off', () async {
    await repo.setQueue([track, track.clone()..path = 'b']);
    repo.activeTrackDuration.value = track.duration;
    player.events.add(PlayerState(true, ProcessingState.ready));
    player.positions.add(const Duration(seconds: 56));
    expect(player.blended, isNull);
    repo.crossfadeSeconds = 3;
    player.positions.add(const Duration(seconds: 56));
    expect(player.blended, isNull);
    player.positions.add(const Duration(seconds: 57));
    await Future<void>.delayed(Duration.zero);
    expect(player.blended, const Duration(seconds: 3));
    await repo.playAtIndex(1, overlap: const Duration(seconds: 2));
    expect(player.blended, const Duration(seconds: 3));
    player.positions.add(const Duration(seconds: 59));
    expect(repo.currentIndex.value, 0);
    expect(repo.currentTrack.value?.path, 'a');
    expect(repo.activeTrackPosition.value, const Duration(seconds: 59));
    player.handoff(const Duration(seconds: 3), const Duration(seconds: 90));
    expect(repo.currentTrack.value?.path, 'b');
    expect(repo.activeTrackPosition.value, const Duration(seconds: 3));
    expect(repo.activeTrackDuration.value, const Duration(seconds: 90));
    expect(repo.currentIndex.value, 1);
    expect(player.starts, 2);
  });
  test('seeking during overlap invalidates the pending handoff', () async {
    await repo.setQueue([track, track.clone()..path = 'b']);
    repo.activeTrackDuration.value = track.duration;
    repo.crossfadeSeconds = 3;
    player.positions.add(const Duration(seconds: 58));
    await Future<void>.delayed(Duration.zero);
    repo.seek(const Duration(seconds: 10));
    player.handoff(const Duration(seconds: 2), track.duration);
    expect(repo.currentIndex.value, 0);
    expect(repo.activeTrackPosition.value, const Duration(seconds: 10));
  });
  test('failed overlap waits for natural completion', () async {
    await repo.setQueue([track, track.clone()..path = 'b']);
    repo.activeTrackDuration.value = track.duration;
    repo.crossfadeSeconds = 3;
    player.failBlend = true;
    player.positions.add(const Duration(seconds: 58));
    await Future<void>.delayed(Duration.zero);
    expect(repo.currentIndex.value, 0);
    player.events.add(PlayerState(true, ProcessingState.completed));
    await Future<void>.delayed(Duration.zero);
    expect(repo.currentIndex.value, 1);
  });
  test('repeat wraps after natural completion', () async {
    await repo.setQueue([track, track.clone()..path = 'b'], startIndex: 1);
    repo.toggleRepeat();
    player.events.add(PlayerState(true, ProcessingState.completed));
    await Future<void>.delayed(Duration.zero);
    expect(repo.currentIndex.value, 0);
    expect(player.starts, 2);
  });

  test('Android artwork follows the cover and Exit closes playback', () async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <String>[];
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      calls.add(call.method);
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    final handler = PlaybackHandler()..attach(repo, player);
    await repo.setQueue([track]);
    final artwork = handler.mediaItem.firstWhere(
      (item) => item?.artUri != null,
    );
    repo.currentAlbumCover.value = Uint8List.fromList([1, 2, 3]);
    final file = File.fromUri((await artwork)!.artUri!);
    expect(await file.readAsBytes(), [1, 2, 3]);
    repo.currentAlbumCover.value = null;
    expect(handler.mediaItem.value?.artUri, isNull);
    final exit = handler.playbackState.value.controls.last;
    expect(exit.label, 'Exit');
    await handler.customAction(exit.customAction!.name);
    expect(
      handler.playbackState.value.processingState,
      AudioProcessingState.idle,
    );
    expect(calls, contains('SystemNavigator.pop'));
  });

  test('home widget shares track updates and playback controls', () async {
    const channel = MethodChannel('tunomize/widget');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final updates = <Map>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      updates.add(call.arguments as Map);
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      channel.setMethodCallHandler(null);
    });
    Future<void> press(String action) async {
      await messenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(MethodCall(action)),
        null,
      );
      await Future<void>.delayed(Duration.zero);
    }

    PlaybackHandler()
      ..attach(repo, player)
      ..connectHomeWidget();
    await repo.setQueue([
      track,
      track.clone()
        ..path = 'b'
        ..title = 'Second',
    ]);
    await Future<void>.delayed(Duration.zero);
    expect(updates.last['title'], 'A');
    expect(updates.last['playing'], isTrue);
    await press('toggle');
    expect(updates.last['playing'], isFalse);
    await press('toggle');
    expect(updates.last['playing'], isTrue);
    await press('shuffle');
    expect(updates.last['shuffle'], true);
    await press('repeat');
    expect(updates.last['repeat'], true);
    await press('next');
    expect(updates.last['title'], 'Second');
    await press('previous');
    expect(updates.last['title'], 'A');

    final platformCalls = <String>[];
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      platformCalls.add(call.method);
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await press('exit');
    expect(updates.last['playing'], isFalse);
    expect(platformCalls, contains('SystemNavigator.pop'));
  });

  test(
    'Android reports the position of duplicate tracks after queue edits',
    () async {
      final handler = PlaybackHandler()..attach(repo, player);
      await repo.setQueue([track, track.clone()..path = 'b', track]);
      expect(handler.queue.value.map((item) => item.id), ['a', 'b', 'a']);
      await handler.skipToQueueItem(2);
      void checkPosition(int index, int count) {
        expect(handler.playbackState.value.queueIndex, index);
        expect(handler.mediaItem.value?.extras, {
          'android.media.metadata.TRACK_NUMBER': index + 1,
          'android.media.metadata.NUM_TRACKS': count,
        });
      }

      checkPosition(2, 3);
      repo.moveTrack(2, 1);
      checkPosition(1, 3);
      repo.removeTrack(0);
      checkPosition(0, 2);
    },
  );

  test('Android controls an active track during library startup', () async {
    final ready = Completer<void>();
    final handler = PlaybackHandler()
      ..attach(repo, player, ready: ready.future);
    await repo.setQueue([track]);
    final pause = handler.pause();
    await Future<void>.delayed(Duration.zero);
    expect(handler.playbackState.value.playing, isFalse);
    ready.complete();
    await pause;
  });

  test('Android play waits for the saved queue on cold start', () async {
    final handler = PlaybackHandler();
    final ready = Completer<void>();
    final play = handler.play();
    handler.attach(repo, player, ready: ready.future);
    await repo.enqueue(track);
    expect(player.starts, 0);
    ready.complete();
    await play;
    expect(player.starts, 1);
  });

  test('Android media buttons survive a transient idle player', () async {
    final handler = PlaybackHandler()..attach(repo, player);
    await repo.setQueue([track, track.clone()..path = 'b']);
    player.events.add(PlayerState(false, ProcessingState.idle));
    expect(
      handler.playbackState.value.processingState,
      AudioProcessingState.loading,
    );
    player.events.add(PlayerState(true, ProcessingState.ready));
    await handler.click(MediaButton.media);
    expect(handler.playbackState.value.playing, isFalse);
    await handler.click(MediaButton.media);
    expect(handler.playbackState.value.playing, isTrue);
    await handler.click(MediaButton.next);
    expect(repo.currentIndex.value, 1);
    await handler.click(MediaButton.previous);
    expect(repo.currentIndex.value, 0);
  });

  test('Android controls share the app queue and playback state', () async {
    final handler = PlaybackHandler()..attach(repo, player);
    await repo.setQueue([track, track.clone()..path = 'b']);
    expect(handler.mediaItem.value?.title, 'A');
    expect(handler.playbackState.value.playing, isTrue);
    await handler.onTaskRemoved();
    expect(vm.selectedTrackStatus.value, TrackStatus.PLAYING);
    await handler.pause();
    expect(vm.selectedTrackStatus.value, TrackStatus.PAUSED);
    await handler.seek(const Duration(seconds: 5));
    expect(
      handler.playbackState.value.updatePosition,
      const Duration(seconds: 5),
    );
    await handler.play();
    await handler.skipToNext();
    await Future<void>.delayed(Duration.zero);
    expect(handler.mediaItem.value?.id, 'b');
    expect(handler.playbackState.value.queueIndex, 1);
    await handler.skipToPrevious();
    await Future<void>.delayed(Duration.zero);
    expect(handler.mediaItem.value?.id, 'a');
    await handler.stop();
    expect(vm.selectedTrackStatus.value, TrackStatus.PAUSED);
    expect(
      handler.playbackState.value.processingState,
      AudioProcessingState.idle,
    );
  });

  test(
    'selection reports playing before play returns and follows interruptions',
    () async {
      await repo.setQueue([track]);
      expect(player.stopped.isCompleted, isFalse);
      expect(vm.selectedTrackStatus.value, TrackStatus.PLAYING);
      player.events.add(PlayerState(false, ProcessingState.ready));
      expect(vm.selectedTrackStatus.value, TrackStatus.PAUSED);
      vm.toggleTrackStatus();
      expect(player.starts, 2);
      vm.toggleTrackStatus();
      expect(vm.selectedTrackStatus.value, TrackStatus.PAUSED);
    },
  );

  test(
    'first tap starts a restored song saved at its end and replays after completion',
    () async {
      await repo.restoreLastTrack([track]);
      expect(player.position, Duration.zero);
      vm.toggleTrackStatus();
      expect(player.starts, 1);
      player.position = track.duration;
      player.events.add(PlayerState(true, ProcessingState.completed));
      await Future<void>.delayed(Duration.zero);
      expect(vm.selectedTrackStatus.value, TrackStatus.PAUSED);
      vm.toggleTrackStatus();
      await Future<void>.delayed(Duration.zero);
      expect(player.position, Duration.zero);
      expect(player.starts, 2);
    },
  );
}
