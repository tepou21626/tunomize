import 'package:material_ui/material_ui.dart';
import 'package:tunomize/ui/core/track_title_widget.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/playlists/widgets/playlists_screen.dart';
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
  @override
  Future<int> preference(String key, int fallback) async => fallback;
  @override
  Future<bool> loadDarkThemeEnabled() async => true;
  @override
  Future<List<String>> loadMusicDirectories() async => [];
  @override
  Future<int> loadMostPlayedLimit() async => 50;
  @override
  Future<int> loadRecentLimit() async => 50;
  @override
  Future<int> loadRecentDays() async => 7;
}

class _Tracks extends Fake implements TracksRepository {}

void main() {
  testWidgets('playlist artist fits below the title in an 88 pixel row', (
    tester,
  ) async {
    final song = Track(
      title: 'Title',
      artist: 'Artist',
      path: 'track',
      duration: Duration.zero,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 88,
            child: Card(
              child: ListTile(
                title: Row(
                  children: [Expanded(child: TrackTitleWidget(track: song))],
                ),
                subtitle: Text(song.artist),
              ),
            ),
          ),
        ),
      ),
    );
    final artist = tester.getRect(find.text('Artist'));
    expect(artist.bottom, lessThanOrEqualTo(88));
    expect(
      artist.top,
      greaterThanOrEqualTo(tester.getRect(find.text('Title')).bottom),
    );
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
