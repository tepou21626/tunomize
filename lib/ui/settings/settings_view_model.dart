import 'package:material_ui/material_ui.dart';
import 'package:tunomize/data/services/storage_service.dart';
import 'package:tunomize/data/repositories/tracks_repository.dart';
import 'package:tunomize/data/repositories/playlists_repository.dart';

class SettingsViewModel extends ChangeNotifier {
  SettingsViewModel({
    required StorageService storageService,
    required TracksRepository tracksRepository,
    required PlaylistsRepository playlistsRepository,
  }) : _storageService = storageService,
       _tracksRepository = tracksRepository,
       _playlistsRepository = playlistsRepository {
    _loadThemePreference();
  }

  final StorageService _storageService;
  final TracksRepository _tracksRepository;
  final PlaylistsRepository _playlistsRepository;
  bool _isDarkTheme = false;
  List<String> _musicDirectories = [];
  int get recentLimit => _playlistsRepository.recentLimit;
  int get recentDays => _playlistsRepository.recentDays;
  Future<void> setRecent({int? limit, int? days}) async {
    _playlistsRepository.configureRecent(
      limit ?? recentLimit,
      days ?? recentDays,
    );
    notifyListeners();
    await _storageService.saveRecent(recentLimit, recentDays);
  }

  int _mostPlayedLimit = 50;

  bool get isDarkTheme => _isDarkTheme;
  ThemeMode get themeMode => _isDarkTheme ? ThemeMode.dark : ThemeMode.light;
  List<String> get musicDirectories => List.unmodifiable(_musicDirectories);
  int get mostPlayedLimit => _mostPlayedLimit;
  ValueNotifier<bool> get audioAccessDenied =>
      _tracksRepository.audioAccessDenied;
  Future<void> rescan() async {
    await _tracksRepository.refreshMusicDirectories();
    await _playlistsRepository.refreshMostPlayed();
  }

  Future<void> _loadThemePreference() async {
    _isDarkTheme = await _storageService.loadDarkThemeEnabled();
    notifyListeners();
    _musicDirectories = await _storageService.loadMusicDirectories();
    _playlistsRepository.configureRecent(
      await _storageService.loadRecentLimit(),
      await _storageService.loadRecentDays(),
    );
    _mostPlayedLimit = (await _storageService.loadMostPlayedLimit())
        .clamp(1, 500)
        .toInt();
    notifyListeners();
    await _playlistsRepository.setMostPlayedLimit(_mostPlayedLimit);
  }

  Future<void> setMostPlayedLimit(int limit) async {
    _mostPlayedLimit = limit.clamp(1, 500).toInt();
    notifyListeners();
    await _storageService.saveMostPlayedLimit(_mostPlayedLimit);
    await _playlistsRepository.setMostPlayedLimit(_mostPlayedLimit);
  }

  Future<void> setMusicDirectories(List<String> directories) async {
    _musicDirectories = directories;
    await _storageService.saveMusicDirectories(directories);
    notifyListeners();
    await rescan();
  }

  Future<void> setDarkTheme(bool enabled) async {
    _isDarkTheme = enabled;
    notifyListeners();
    await _storageService.saveDarkThemeEnabled(enabled);
  }
}
