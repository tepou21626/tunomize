import 'package:tunomize/data/services/options.dart';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tunomize/data/services/storage_service.dart';
import 'package:tunomize/data/repositories/tracks_repository.dart';
import 'package:tunomize/data/repositories/playlists_repository.dart';

class SettingsViewModel extends ChangeNotifier {
  SettingsViewModel({
    this.onFadeChanged,
    required StorageService storageService,
    required TracksRepository tracksRepository,
    required PlaylistsRepository playlistsRepository,
  }) : _storageService = storageService,
       _tracksRepository = tracksRepository,
       _playlistsRepository = playlistsRepository {
    options.addListener(notifyListeners);
    ready = _loadThemePreference();
  }

  @override
  void dispose() {
    options.removeListener(notifyListeners);
    super.dispose();
  }

  Future<void> reset() async {
    for (final o in Option.values) {
      await o.set(o.initial);
    }
    if (Platform.isAndroid) {
      await setBluetooth(false);
      await channel.invokeMethod('blocked', <String>[]);
      await channel.invokeMethod('wired', false);
    }
    await restorePreferences({
      'dark': false,
      'artwork': false,
      'order': defaultHomeOrder,
      'hidden': 0,
      'palette': 0,
      'fade': -5,
      'recentLimit': 50,
      'recentDays': 7,
      'mostPlayed': 50,
    });
  }

  final StorageService _storageService;
  late final Future<void> ready;
  final TracksRepository _tracksRepository;
  final PlaylistsRepository _playlistsRepository;
  final ValueChanged<int>? onFadeChanged;
  static const palettes = {
    'Iris': Color(0xff7156e8),
    'Lagoon': Color(0xff008578),
    'Rose': Color(0xffc33162),
    'Amber': Color(0xffcf7300),
    'Ocean': Color(0xff1264cf),
  };

  // Preserve selections from the expanded palette in preferences and exports.
  static const retiredPalettes = {5: 0, 6: 4, 7: 1, 8: 2, 9: 3, 10: 0};
  static int resolvePalette(int index) => retiredPalettes[index] ?? index;
  // These indices are stored in the hidden-section mask and older backups.
  static const sections = [
    'Spotlight',
    'Daily picks',
    'Genre of the day',
    'Playlists',
    'Last played playlist',
    'Listening statistics',
    'Recently played',
    'Favorite artists',
    'Recently added',
    'Discover',
    'Made for you',
    'On repeat',
    'Forgotten favorites',
    'Rediscover an album',
  ];
  static const defaultHomeOrder = [
    'Spotlight',
    'Daily picks',
    'Recently played',
    'Playlists',
    'Made for you',
    'Recently added',
    'Discover',
    'Last played playlist',
    'Favorite artists',
    'On repeat',
    'Genre of the day',
    'Forgotten favorites',
    'Rediscover an album',
    'Listening statistics',
  ];
  List<String> homeOrder = defaultHomeOrder;
  int _hidden = 0;
  Map<String, Object> backupPreferences() => {
    'dark': isDarkTheme,
    'palette': palette,
    'artwork': artworkTheme,
    'order': homeOrder,
    'hidden': _hidden,
    'fade': fade ? seconds : -seconds,
    'recentLimit': recentLimit,
    'recentDays': recentDays,
    'mostPlayed': mostPlayedLimit,
  };

  static void validatePreferences(Map<String, dynamic> values) {
    bool within(String name, int min, int max) {
      final value = values[name];
      return value is int && value >= min && value <= max;
    }

    final order = values['order'];
    // Older backups predate the three discovery shelves.
    final expected = order is List && const [6, 9].contains(order.length)
        ? sections.take(order.length)
        : sections;
    if (values['dark'] is! bool ||
        values['artwork'] is! bool ||
        order is! List ||
        order.length != expected.length ||
        !order.toSet().containsAll(expected) ||
        !within('palette', 0, palettes.length + retiredPalettes.length - 1) ||
        !within('hidden', 0, (1 << expected.length) - 2) ||
        !within('fade', -12, 12) ||
        values['fade'] == 0 ||
        !within('recentLimit', 1, 500) ||
        !within('recentDays', 1, 500) ||
        !within('mostPlayed', 1, 500)) {
      throw const FormatException('Invalid backup preferences.');
    }
  }

  Future<void> restorePreferences(Map<String, dynamic> values) async {
    validatePreferences(values);
    await _storageService.saveDarkThemeEnabled(values['dark'] as bool);
    await _storageService.saveHomeOrder(
      List<String>.from(values['order'] as List),
    );
    await _storageService.savePreference(
      'artworkTheme',
      values['artwork'] == true ? 1 : 0,
    );
    await _storageService.savePreference(
      'hiddenSections',
      values['hidden'] as int,
    );
    await _storageService.savePreference(
      'palette',
      resolvePalette(values['palette'] as int),
    );
    await _storageService.savePreference('fade', values['fade'] as int);
    await _storageService.saveRecent(
      values['recentLimit'] as int,
      values['recentDays'] as int,
    );
    await _storageService.saveMostPlayedLimit(values['mostPlayed'] as int);
    await _loadThemePreference();
  }

  bool visible(String name) => _hidden & (1 << sections.indexOf(name)) == 0;
  List<String> get visibleHome => homeOrder.where(visible).toList();
  void toggleSection(String name) {
    if (visible(name) && visibleHome.length == 1) return;
    _hidden ^= 1 << sections.indexOf(name);
    notifyListeners();
    _storageService.savePreference('hiddenSections', _hidden);
  }

  void resetHome() {
    _hidden = 0;
    homeOrder = defaultHomeOrder;
    notifyListeners();
    _storageService.savePreference('hiddenSections', 0);
    _storageService.saveHomeOrder(defaultHomeOrder);
  }

  void reorderHome(int from, int to) {
    final order = homeOrder.toList();
    order.insert(to, order.removeAt(from));
    homeOrder = order;
    notifyListeners();
    _storageService.saveHomeOrder(order);
  }

  bool artworkTheme = false;
  void setArtworkTheme(bool value) {
    artworkTheme = value;
    notifyListeners();
    _storageService.savePreference('artworkTheme', value ? 1 : 0);
  }

  int palette = 0;
  Color get seed => Option.customAccent.enabled
      ? Color(0xff000000 + Option.customAccent.value - 1)
      : palettes.values.elementAt(palette);
  void setPalette(int i) {
    if (Option.customAccent.enabled) Option.customAccent.set(0);
    palette = i;
    notifyListeners();
    _storageService.savePreference('palette', i);
  }

  int seconds = 5;
  bool fade = false;
  void setFade(bool enabled, int duration) {
    seconds = duration;
    fade = enabled;
    onFadeChanged?.call(enabled ? seconds : 0);
    notifyListeners();
    _storageService.savePreference('fade', enabled ? seconds : -seconds);
  }

  static const channel = MethodChannel('tunomize/widget');
  bool bluetooth = false;
  Future<void> setBluetooth(bool enabled) async {
    await channel.invokeMethod<void>('bluetooth', enabled);
    bluetooth = enabled;
    notifyListeners();
  }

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
    palette = resolvePalette(
      await _storageService.preference('palette', 0),
    ).clamp(0, palettes.length - 1);
    artworkTheme = await _storageService.preference('artworkTheme', 0) == 1;
    homeOrder = {
      ...(await _storageService.homeOrder()).where(sections.contains),
      ...defaultHomeOrder,
    }.toList();
    _hidden = await _storageService.preference('hiddenSections', 0);
    if (visibleHome.isEmpty) _hidden = 0;
    final saved = await _storageService.preference('fade', -5);
    seconds = saved.abs().clamp(1, 12);
    fade = saved > 0;
    onFadeChanged?.call(fade ? seconds : 0);
    if (Platform.isAndroid) {
      bluetooth = await channel.invokeMethod<bool>('bluetoothEnabled') ?? false;
    }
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
