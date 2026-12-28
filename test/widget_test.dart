import 'package:tunomize/ui/core/track_sort.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/ui/collection/widgets/collection_screen.dart';
import 'package:tunomize/ui/core/song_row_content.dart';
import 'package:tunomize/domain/models/track.dart';
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunomize/data/repositories/playlists_repository.dart';
import 'package:tunomize/data/repositories/tracks_repository.dart';
import 'package:tunomize/data/services/database_service.dart';
import 'package:tunomize/data/services/file_service.dart';
import 'package:tunomize/data/services/storage_service.dart';
import 'package:tunomize/domain/models/playlist.dart';
import 'package:tunomize/ui/settings/settings_view_model.dart';

class _Database extends DatabaseService {
  final ready = Completer<void>();
  final names = <String>[];

  @override
  Future<List<Map<String, Object?>>> getPlaylists() async {
    await ready.future;
    return [];
  }

  @override
  Future<int> createPlaylist(String name) async {
    names.add(name);
    return names.length;
  }
}

class _Storage extends Fake implements StorageService {
  List<String> order = [];
  bool dark = true;
  @override
  Future<void> saveDarkThemeEnabled(bool enabled) async {
    dark = enabled;
  }

  @override
  Future<void> saveRecent(int limit, int days) async {
    prefs['limit'] = limit;
    prefs['days'] = days;
  }

  @override
  Future<void> saveMostPlayedLimit(int limit) async {
    prefs['most'] = limit;
  }

  final prefs = <String, int>{};
  @override
  Future<void> savePreference(String key, int value) async {
    prefs[key] = value;
  }

  @override
  Future<void> saveHomeOrder(List<String> value) async {
    order = value;
  }

  @override
  Future<List<String>> homeOrder() async => order;
  @override
  Future<int> preference(String key, int fallback) async =>
      prefs[key] ?? fallback;
  @override
  Future<bool> loadDarkThemeEnabled() async => dark;
  @override
  Future<List<String>> loadMusicDirectories() async => [];
  @override
  Future<int> loadMostPlayedLimit() async => prefs['most'] ?? 50;
  @override
  Future<int> loadRecentLimit() async => prefs['limit'] ?? 50;
  @override
  Future<int> loadRecentDays() async => prefs['days'] ?? 7;
}

class _Tracks extends Fake implements TracksRepository {}

void main() {
  test(
    'restored preferences survive reload and invalid inputs write nothing',
    () async {
      final db = _Database()..ready.complete();
      final repo = PlaylistsRepository(databaseService: db, tracks: () => []);
      addTearDown(repo.dispose);
      final storage = _Storage();
      SettingsViewModel load() => SettingsViewModel(
        storageService: storage,
        tracksRepository: _Tracks(),
        playlistsRepository: repo,
      );
      final vm = load();
      await vm.ready;
      final backup = {
        ...vm.backupPreferences(),
        'dark': false,
        'fade': 9,
        'artwork': true,
        'palette': 2,
        'order': SettingsViewModel.sections.reversed.toList(),
        'hidden': 1,
        'recentLimit': 11,
        'recentDays': 6,
        'mostPlayed': 80,
      };
      await vm.restorePreferences(backup);
      await expectLater(
        vm.restorePreferences({...backup, 'dark': true, 'palette': -1}),
        throwsFormatException,
      );
      final restored = load();
      await restored.ready;
      expect(restored.backupPreferences(), backup);
      expect(restored.visibleHome, isNot(contains('Spotlight')));
    },
  );
  test('home order and artwork theme survive settings reload', () async {
    final db = _Database();
    final repo = PlaylistsRepository(databaseService: db, tracks: () => []);
    final storage = _Storage();
    SettingsViewModel load() => SettingsViewModel(
      storageService: storage,
      tracksRepository: _Tracks(),
      playlistsRepository: repo,
    );
    final settings = load();
    await Future<void>.delayed(Duration.zero);
    settings.reorderHome(3, 0);
    settings.toggleSection('Spotlight');
    settings.setArtworkTheme(true);
    final restored = load();
    await Future<void>.delayed(Duration.zero);
    expect(restored.homeOrder.first, 'Playlists');
    expect(restored.visibleHome, isNot(contains('Spotlight')));
    for (final name in restored.homeOrder) {
      if (restored.visible(name)) restored.toggleSection(name);
    }
    expect(restored.visibleHome, hasLength(1));
    restored.resetHome();
    expect(restored.visibleHome, SettingsViewModel.defaultHomeOrder);
    expect(restored.visibleHome, unorderedEquals(SettingsViewModel.sections));
    expect(restored.artworkTheme, isTrue);
    db.ready.complete();
    await repo.refreshMostPlayed();
  });
  testWidgets('song and playlist links open the named collection details', (
    tester,
  ) async {
    final track = Track(
      title: 'Song',
      artist: 'Artist',
      album: 'Album',
      path: 'song',
      duration: Duration.zero,
    );
    final destinations = <(int, String)>[];
    for (final position in <int?>[null, 1]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Provider<OpenCollection>.value(
              value: (tab, name) => destinations.add((tab, name)),
              child: InkWell(
                onTap: () => fail('Playback triggered'),
                child: SongRowContent(
                  track: track,
                  position: position,
                  showYear: position != null,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.textContaining('Artist'));
      await tester.tap(find.text('Album'));
      expect(destinations, [(1, 'Artist'), (2, 'Album')]);
      destinations.clear();
    }
  });

  testWidgets('song rows center metadata and keep the index at the right', (
    tester,
  ) async {
    final song = Track(
      title: 'Title',
      artist: 'Artist',
      path: 'track',
      duration: Duration.zero,
      playCount: 42,
    );
    for (final index in <int?>[null, 12]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              height: 82,
              width: 360,
              child: SongRowContent(
                track: song,
                position: index,
                trailing: const SizedBox(width: 96),
              ),
            ),
          ),
        ),
      );
      final artist = tester.getRect(find.text('Artist'));
      final title = tester.getRect(find.text('Title'));
      expect(artist.top, greaterThan(title.bottom));
      expect((title.top + artist.bottom) / 2, closeTo(41, .1));
      expect(find.textContaining('plays'), findsNothing);
      if (index != null) {
        final badge = tester.getRect(find.text('12'));
        expect(badge.center.dy, closeTo(41, .1));
        expect(badge.left, greaterThan(300));
      }
    }
  });
  test('playlist sorts preserve index order, with unknown years last', () {
    Track song(String name, int? year, int day) => Track(
      title: name,
      path: name,
      artist: 'Band',
      duration: Duration.zero,
      year: year == null ? null : DateTime(year),
      addedAt: DateTime(2026, 1, day),
    );
    final songs = [song('Z', null, 3), song('b', 1990, 1), song('A', 2001, 2)];
    String order(PlaylistSort sort) =>
        sortedPlaylist(songs, sort).map((t) => t.title).join();
    expect(order(PlaylistSort.title), 'AbZ');
    expect(order(PlaylistSort.year), 'bAZ');
    expect(order(PlaylistSort.added), 'ZAb');
    expect(order(PlaylistSort.original), 'ZbA');
  });
  test('Most Recent follows rescans and excludes week-old additions', () async {
    final db = _Database()..ready.complete();
    final times = ValueNotifier<Map<String, DateTime>>({});
    final repo = PlaylistsRepository(
      databaseService: db,
      tracks: () => [],
      addedTimes: times,
    );
    addTearDown(repo.dispose);
    await repo.refreshMostPlayed();
    final now = DateTime.now();
    times.value = {
      'older': now.subtract(const Duration(days: 6)),
      'expired': now.subtract(const Duration(days: 7)),
      'future': now.add(const Duration(days: 1)),
      'newer': now,
    };
    final playlist = repo.playlists.singleWhere((p) => p.isMostRecent);
    expect(playlist.trackPaths, ['newer', 'older']);
    expect(playlist.isSystemPlaylist, isTrue);
    repo.configureRecent(1, 9);
    expect(repo.playlists.singleWhere((p) => p.isMostRecent).trackPaths, [
      'newer',
    ]);
    repo.configureRecent(50, 9);
    expect(repo.playlists.singleWhere((p) => p.isMostRecent).trackPaths, [
      'newer',
      'older',
      'expired',
    ]);
    repo.configureRecent(50, 7);
    await expectLater(repo.reorder(playlist, 0, 1), throwsStateError);
    await expectLater(repo.create('MOST RECENT'), throwsStateError);
    times.value = {
      for (var i = 59; i >= 0; i--)
        'song-$i': now.subtract(Duration(minutes: i)),
    };
    expect(
      repo.playlists.singleWhere((p) => p.isMostRecent).trackPaths,
      List.generate(50, (i) => 'song-$i'),
    );
    times.value = {};
    expect(
      repo.playlists.singleWhere((p) => p.isMostRecent).trackPaths,
      isEmpty,
    );
  });

  test('empty library keeps system playlists and early creation', () async {
    final db = _Database();
    final repo = PlaylistsRepository(databaseService: db, tracks: () => []);
    final creation = repo.create('Road trip');
    db.ready.complete();
    await creation;
    await repo.refreshMostPlayed();
    expect(repo.playlists.map((p) => p.name), [
      Playlist.likedSongsName,
      Playlist.mostPlayedName,
      Playlist.mostRecentName,
      'Road trip',
    ]);
  });

  test(
    'dark theme notifies listeners before playlist loading completes',
    () async {
      final db = _Database();
      final repo = PlaylistsRepository(databaseService: db, tracks: () => []);
      final settings = SettingsViewModel(
        storageService: _Storage(),
        tracksRepository: _Tracks(),
        playlistsRepository: repo,
      );
      var dark = false;
      settings.addListener(() => dark = settings.isDarkTheme);
      await Future<void>.delayed(Duration.zero);
      expect(dark, isTrue);
      db.ready.complete();
      await repo.refreshMostPlayed();
    },
  );

  test('scan includes nested MP3 files and ignores other files', () async {
    final root = await Directory.systemTemp.createTemp('tunomize');
    addTearDown(() => root.delete(recursive: true));
    final song = await File(
      '${root.path}/Music/song.MP3',
    ).create(recursive: true);
    await File('${root.path}/notes.txt').create();
    final files = await FileService().listMp3Files(root.path);
    expect(files.single.absolute.uri, song.absolute.uri);
  });
}
