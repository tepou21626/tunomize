import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'dart:io';
import 'package:tunomize/assets/constants.dart';
import 'package:tunomize/data/services/file_service.dart';
import 'package:tunomize/domain/models/track.dart';

class StorageService {
  StorageService({required FileService fileService})
    : _fileService = fileService;

  final FileService _fileService;
  final _storage = SharedPreferencesAsync();

  Future<List<String>> homeOrder() async =>
      await _storage.getStringList('homeOrder') ?? [];
  Future<void> saveHomeOrder(List<String> order) =>
      _storage.setStringList('homeOrder', order);

  Future<int> preference(String key, int fallback) async =>
      await _storage.getInt(key) ?? fallback;
  Future<void> savePreference(String key, int value) =>
      _storage.setInt(key, value);
  Future<void> forgetPlayback() async {
    await _storage.remove(StorageConstants.PLAYBACK_STATE);
    await _storage.remove(StorageConstants.SELECTED_TRACK_PATH);
  }

  void saveSelectedTrack(Track track) {
    _storage.setString(StorageConstants.SELECTED_TRACK_PATH, track.path);
  }

  Future<void> savePlaybackState({
    required List<String> queuePaths,
    required int currentIndex,
    required int positionMilliseconds,
    required double volume,
    bool repeat = false,
    List<int>? sourceOrder,
    String shuffleMode = 'random',
    List<String> recentPlays = const [],
  }) => _storage.setString(
    StorageConstants.PLAYBACK_STATE,
    jsonEncode({
      'queuePaths': queuePaths,
      'currentIndex': currentIndex,
      'positionMilliseconds': positionMilliseconds,
      'volume': volume,
      'repeat': repeat,
      'sourceOrder': sourceOrder,
      'shuffleMode': shuffleMode,
      'recentPlays': recentPlays,
    }),
  );

  Future<Map<String, dynamic>?> loadPlaybackState() async {
    final value = await _storage.getString(StorageConstants.PLAYBACK_STATE);
    if (value == null) return null;
    try {
      return (jsonDecode(value) as Map).cast<String, dynamic>();
    } catch (_) {
      return null;
    }
  }

  Future<Track?> loadSelectedTrack() async {
    String? trackPath = await _storage.getString(
      StorageConstants.SELECTED_TRACK_PATH,
    );

    if (trackPath == null) return null;

    return _fileService.loadTrackDataFromPath(trackPath);
  }

  Future<bool> loadDarkThemeEnabled() async =>
      await _storage.getBool(StorageConstants.DARK_THEME_ENABLED) ?? false;

  Future<void> saveDarkThemeEnabled(bool enabled) =>
      _storage.setBool(StorageConstants.DARK_THEME_ENABLED, enabled);

  Future<int> loadRecentLimit() async =>
      await _storage.getInt('recentLimit') ?? 50;
  Future<int> loadRecentDays() async =>
      await _storage.getInt('recentDays') ?? 7;
  Future<void> saveRecent(int limit, int days) async {
    await _storage.setInt('recentLimit', limit);
    await _storage.setInt('recentDays', days);
  }

  Future<int> loadMostPlayedLimit() async =>
      await _storage.getInt(StorageConstants.MOST_PLAYED_LIMIT) ?? 50;

  Future<void> saveMostPlayedLimit(int limit) =>
      _storage.setInt(StorageConstants.MOST_PLAYED_LIMIT, limit);

  Future<List<String>> loadMusicDirectories() async {
    final value = await _storage.getString(StorageConstants.MUSIC_DIRECTORIES);
    if (value == null) {
      if (Platform.isWindows) {
        final userDirectory = Platform.environment['USERPROFILE'];
        if (userDirectory == null || userDirectory.isEmpty) return [];
        return [
          '$userDirectory${Platform.pathSeparator}Music',
          '$userDirectory${Platform.pathSeparator}Downloads',
        ];
      }
      if (Platform.isAndroid) {
        const sharedStorage = '/storage/emulated/0';
        return ['$sharedStorage/Music', '$sharedStorage/Download'];
      }
      return [];
    }
    return (jsonDecode(value) as List).cast<String>();
  }

  Future<void> saveMusicDirectories(List<String> directories) => _storage
      .setString(StorageConstants.MUSIC_DIRECTORIES, jsonEncode(directories));
}
