import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum Option {
  resume(1),
  wired,
  bluetoothProtection(1, 2),
  bluetoothThreshold(70, 100),
  bluetoothLimit(30, 100),
  silence,
  replayGain,
  blur(16, 40),
  intensity(20, 60),
  motion(2, 3),
  slideText,
  articles,
  highlight(1),
  lyricsAwake,
  playingAwake,
  private,
  offline,
  backups(0, 2),
  amoled,
  corners(24, 48),
  density(1, 2),
  nextPreview,
  compactArtwork(1),
  albumLayout(2, 3),
  indicator(2, 2),
  translucent(1),
  adaptivePlayer(1),
  playerLayout(0, 2),
  shortcut(0, 4),
  customAccent(0, 0x1000000);

  const Option([this.initial = 0, this.max = 1]);
  final int initial, max;
  int get value => options.values[this] ?? initial;
  bool get enabled => value != 0;
  Future<void> set(int value) => options.set(this, value);
}

final awakeLyrics = <Object>{};
bool playing = false;
bool _awake = false;
void syncWake() {
  final next =
      playing && Option.playingAwake.enabled ||
      awakeLyrics.isNotEmpty && Option.lyricsAwake.enabled;
  if (_awake == next) return;
  _awake = next;
  WakelockPlus.toggle(enable: next).catchError((Object error) {
    debugPrint('Screen wake failed: $error');
  });
}

final options = AppOptions();

class AppOptions extends ChangeNotifier {
  final values = <Option, int>{};
  late final prefs = SharedPreferencesAsync();
  Future<void> load() async {
    final saved = await prefs.getAll();
    for (final o in Option.values) {
      final v = saved['option.${o.name}'];
      if (v is int) values[o] = v.clamp(0, o.max);
    }
    notifyListeners();
  }

  Future<void> set(Option o, int v) async {
    values[o] = v.clamp(0, o.max);
    syncWake();
    notifyListeners();
    await prefs.setInt('option.${o.name}', o.value);
  }
}

String sortKey(String title) {
  final key = title.trim().toLowerCase();
  return Option.articles.enabled
      ? key.replaceFirst(RegExp(r'^(the|an|a)\s+'), '')
      : key;
}
