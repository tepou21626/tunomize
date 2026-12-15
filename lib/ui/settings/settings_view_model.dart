import 'package:flutter/material.dart';
import 'package:tunomize/data/services/storage_service.dart';
import 'package:tunomize/data/repositories/tracks_repository.dart';

class SettingsViewModel extends ChangeNotifier {
  SettingsViewModel({required StorageService storageService, required TracksRepository tracksRepository})
    : _storageService = storageService, _tracksRepository = tracksRepository {
    _loadThemePreference();
  }

  final StorageService _storageService;
  final TracksRepository _tracksRepository;
  bool _isDarkTheme = false;
  List<String> _musicDirectories = [];

  bool get isDarkTheme => _isDarkTheme;
  ThemeMode get themeMode => _isDarkTheme ? ThemeMode.dark : ThemeMode.light;
  List<String> get musicDirectories => List.unmodifiable(_musicDirectories);

  Future<void> _loadThemePreference() async {
    _isDarkTheme = await _storageService.loadDarkThemeEnabled();
    _musicDirectories = await _storageService.loadMusicDirectories();
    notifyListeners();
  }

  Future<void> setMusicDirectories(List<String> directories) async {
    _musicDirectories = directories;
    await _storageService.saveMusicDirectories(directories);
    notifyListeners();
    await _tracksRepository.refreshMusicDirectories();
  }

  Future<void> setDarkTheme(bool enabled) async {
    _isDarkTheme = enabled;
    notifyListeners();
    await _storageService.saveDarkThemeEnabled(enabled);
  }
}
