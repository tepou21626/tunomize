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
  List<int> centers = frequencies;
  List<double> quality = List.filled(5, .7);
  String _profile = 'eq';
  bool get deviceProfile => _profile != 'eq';
  Future<void> output(String? address) async {
    final key = address == null ? 'eq' : 'eq.device.$address';
    if (key == _profile) return;
    await _pending;
    _profile = key;
    await restore();
    notifyListeners();
  }

  bool enabled = false;
  bool unavailable = false;
  final _sessions = <Object, int>{};
  Future<void> _pending = Future.value();

  Future<void> restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final profile = prefs.containsKey('$_profile.gains') ? _profile : 'eq';
      final saved = prefs
          .getStringList('$profile.gains')
          ?.map(int.parse)
          .toList();
      final hz = prefs
          .getStringList('$profile.centers')
          ?.map(int.parse)
          .toList();
      final q = prefs.getStringList('$profile.q')?.map(double.parse).toList();
      centers =
          hz != null && hz.length == 5 && hz.every((v) => v >= 20 && v <= 20000)
          ? hz
          : frequencies;
      quality = q != null && q.length == 5 && q.every((v) => v >= .1 && v <= 10)
          ? q
          : List.filled(5, .7);
      if (saved != null &&
          saved.length == frequencies.length &&
          saved.every((g) => g.abs() <= 10)) {
        gains = saved;
        enabled = prefs.getBool('$profile.enabled') ?? false;
        await _apply();
      } else if (enabled) {
        update(false, presets['Flat']!);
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

  static String filter(
    List<int> levels, {
    List<int> hz = frequencies,
    List<double>? q,
  }) => [
    for (var i = 0; i < frequencies.length; i++)
      if (levels[i] != 0)
        'equalizer=f=${hz[i]}:t=q:w=${q?[i] ?? 0.7}:g=${levels[i]}',
  ].join(',');

  Future<void> _apply({bool save = false}) => _pending = _pending.then((
    _,
  ) async {
    final levels = enabled ? gains : presets['Flat']!;
    try {
      if (Platform.isWindows) {
        await JustAudioMediaKit.setAudioFilter(
          filter(levels, hz: centers, q: quality),
        );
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
        await prefs.setStringList(
          '$_profile.gains',
          gains.map((g) => '$g').toList(),
        );
        await prefs.setBool('$_profile.enabled', enabled);
        await prefs.setStringList(
          '$_profile.centers',
          centers.map((g) => '$g').toList(),
        );
        await prefs.setStringList(
          '$_profile.q',
          quality.map((g) => '$g').toList(),
        );
      } catch (e) {
        debugPrint('Saving equalizer: $e');
      }
    }
  });
}
