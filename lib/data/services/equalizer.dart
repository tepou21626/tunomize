import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:just_audio_media_kit/just_audio_media_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

final equalizer = PlaybackEq();

class PlaybackEq extends ChangeNotifier {
  static const frequencies = [60, 230, 910, 3600, 14000];
  static const presets = {
    'Flat': [0, 0, 0, 0, 0],
    'Bass': [6, 4, 0, 0, 0],
    'Vocals': [-2, 0, 4, 3, 0],
    'Bright': [0, 0, 0, 3, 5],
    'Rock': [4, 2, -2, 2, 4],
  };
  List<int> gains = presets['Flat']!;
  bool enabled = false;
  bool unavailable = false;
  final _sessions = <Object, int>{};
  Future<void> _pending = Future.value();

  Future<void> restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList('eq.gains')?.map(int.parse).toList();
      if (saved != null &&
          saved.length == frequencies.length &&
          saved.every((g) => g.abs() <= 10)) {
        gains = saved;
        enabled = prefs.getBool('eq.enabled') ?? false;
        if (enabled) await _apply();
      }
    } catch (e) {
      debugPrint('Equalizer settings: $e');
    }
  }

  void session(Object player, int? id) {
    if (id == null || id <= 0) {
      _sessions.remove(player);
    } else {
      _sessions[player] = id;
    }
    if (enabled) _apply();
  }

  void update(bool on, List<int> levels) {
    enabled = on;
    gains = List.unmodifiable(levels);
    notifyListeners();
    _apply(save: true);
  }

  static String filter(List<int> levels) => [
    for (var i = 0; i < frequencies.length; i++)
      if (levels[i] != 0)
        'equalizer=f=${frequencies[i]}:t=q:w=0.7:g=${levels[i]}',
  ].join(',');

  Future<void> _apply({bool save = false}) => _pending = _pending.then((
    _,
  ) async {
    final levels = enabled ? gains : presets['Flat']!;
    try {
      if (Platform.isWindows) {
        await JustAudioMediaKit.setAudioFilter(filter(levels));
      } else if (Platform.isAndroid) {
        await const MethodChannel('tunomize/eq').invokeMethod<void>('apply', {
          'sessions': _sessions.values.toSet().toList(),
          'gains': levels,
          'frequencies': frequencies,
        });
      }
      unavailable = false;
    } catch (e) {
      unavailable = true;
      debugPrint('Equalizer unavailable: $e');
    }
    notifyListeners();
    if (save) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setStringList('eq.gains', gains.map((g) => '$g').toList());
        await prefs.setBool('eq.enabled', enabled);
      } catch (e) {
        debugPrint('Saving equalizer: $e');
      }
    }
  });
}
