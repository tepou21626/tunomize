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
  Future<bool> loadDarkThemeEnabled() async => true;
  @override
  Future<List<String>> loadMusicDirectories() async => [];
  @override
  Future<int> loadMostPlayedLimit() async => 50;
}

class _Tracks extends Fake implements TracksRepository {}

void main() {
  test('empty library keeps both system playlists and early creation', () async {
    final db = _Database();
    final repo = PlaylistsRepository(databaseService: db, tracks: () => []);
    final creation = repo.create('Road trip');
    db.ready.complete();
    await creation;
    await repo.refreshMostPlayed();
    expect(repo.playlists.map((p) => p.name), [
      Playlist.likedSongsName,
      Playlist.mostPlayedName,
      'Road trip',
    ]);
  });

  test('dark theme notifies listeners before playlist loading completes', () async {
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
  });

  test('scan includes nested MP3 files and ignores other files', () async {
    final root = await Directory.systemTemp.createTemp('tunomize');
    addTearDown(() => root.delete(recursive: true));
    final song = await File('${root.path}/Music/song.MP3').create(recursive: true);
    await File('${root.path}/notes.txt').create();
    final files = await FileService().listMp3Files(root.path);
    expect(files.single.absolute.uri, song.absolute.uri);
  });
}
