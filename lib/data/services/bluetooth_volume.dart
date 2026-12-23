import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'options.dart';

enum _Phase { normal, checking, ready, fading, blocked }

enum Protection { off, smart, fixed }

typedef MediaOutput = ({
  bool bluetooth,
  String? address,
  int? id,
  int level,
  int max,
});

const _channel = MethodChannel('tunomize/widget');

Future<MediaOutput> readMediaOutput() async {
  final data = await _channel.invokeMapMethod<String, dynamic>('mediaOutput');
  return (
    bluetooth: data!['bluetooth'] as bool,
    address: data['address'] as String?,
    id: data['id'] as int?,
    level: data['level'] as int,
    max: data['max'] as int,
  );
}

/// Keep the user's slider separate from the short mute and fade on route changes.
class BluetoothVolume {
  BluetoothVolume({
    required this.volume,
    required this.apply,
    required this.pause,
    required this.isPlaying,
    this.read = readMediaOutput,
    this.delay = _wait,
    this.warning = _toast,
  }) {
    _last = _config;
    options.addListener(_settingsChanged);
  }
  final ValueNotifier<double> volume;
  final Future<void> Function(double) apply;
  final VoidCallback pause;
  final bool Function() isPlaying;
  final Future<MediaOutput> Function() read;
  final Future<void> Function(Duration) delay;
  final ValueChanged<String> warning;
  static Future<void> _wait(Duration d) => Future<void>.delayed(d);
  static void _toast(String text) {
    unawaited(_channel.invokeMethod<void>('volumeWarning', text));
  }

  final effective = ValueNotifier<double>(1);
  final carSelected = ValueNotifier(false);
  final active = ValueNotifier<MediaOutput?>(null);
  final Map<String, double> remembered = {};
  final Set<String> cars = {};
  static const prefix = 'bluetooth.volume.';
  static const carKey = 'bluetooth.cars';
  (int, int, int) get _config => (
    Option.bluetoothProtection.value,
    Option.bluetoothThreshold.value,
    Option.bluetoothLimit.value,
  );
  late (int, int, int) _last;
  Protection get mode => Protection.values[Option.bluetoothProtection.value];
  double get threshold => Option.bluetoothThreshold.value / 100;
  double get limit => Option.bluetoothLimit.value / 100;
  double? _base;
  double get savedVolume => _base ?? volume.value;
  bool get car =>
      active.value?.address != null && cars.contains(active.value!.address);
  _Phase _phase = _Phase.normal;
  bool get _muted => _phase != _Phase.normal;
  int _revision = 0;
  Future<bool>? _pending;
  bool _disposed = false;

  Future<void> load() async {
    final values = await options.prefs.getAll();
    for (final entry in values.entries) {
      if (entry.key.startsWith(prefix) && entry.value is double) {
        remembered[entry.key.substring(prefix.length)] = (entry.value as double)
            .clamp(0, 1);
      }
    }
    cars.addAll(await options.prefs.getStringList(carKey) ?? []);
    _last = _config;
  }

  void dispose() {
    _disposed = true;
    _revision++;
    options.removeListener(_settingsChanged);
  }

  void _settingsChanged() {
    if (_last == _config) return;
    _last = _config;
    unawaited(routeChanged());
  }

  Future<void> setCar(String address, bool enabled) async {
    if (enabled) {
      cars.add(address);
    } else {
      cars.remove(address);
    }
    carSelected.value = car;
    await options.prefs.setStringList(carKey, cars.toList());
    await routeChanged();
  }

  Future<void> reset() async {
    final keys = remembered.keys.toList();
    remembered.clear();
    cars.clear();
    await routeChanged();
    await options.prefs.remove(carKey);
    for (final key in keys) {
      await options.prefs.remove('$prefix$key');
    }
  }

  Future<void> _output(double value) {
    effective.value = value;
    return apply(value);
  }

  void adjust(double value) {
    final device = active.value;
    final maxVolume = device?.bluetooth == true && mode == Protection.fixed
        ? limit
        : 1.0;
    volume.value = value.clamp(0, maxVolume);
    if (!_muted) unawaited(_output(volume.value));
    final address = device?.address;
    if ((_phase == _Phase.normal ||
            _phase == _Phase.ready ||
            _phase == _Phase.fading) &&
        mode == Protection.smart &&
        address != null) {
      remembered[address] = volume.value;
      unawaited(options.prefs.setDouble('$prefix$address', volume.value));
    }
  }

  Future<void> restore(double value) async {
    if (_base != null) {
      _base = value;
      return;
    }
    volume.value = value;
    if (!_muted) await _output(value);
  }

  // Newer callbacks supersede stale checks and fades, including during autoplay.
  Future<bool> routeChanged() {
    final revision = ++_revision;
    final work = _settle(revision);
    _pending = work;
    return work.whenComplete(() {
      if (revision == _revision) _pending = null;
    });
  }

  Future<bool> _settle(int revision) async {
    try {
      if (mode == Protection.off) {
        active.value = null;
        carSelected.value = false;
        _base = null;
        _phase = _Phase.normal;
        await _output(volume.value);
        return true;
      }
      _phase = _Phase.checking;
      await _output(0);
      MediaOutput? previous;
      for (var i = 0; i < 6; i++) {
        await delay(const Duration(milliseconds: 300));
        if (revision != _revision) return false;
        final sample = await read();
        if (revision != _revision) return false;
        if (sample == previous) {
          final old = active.value;
          active.value = sample;
          carSelected.value = car;
          if (!sample.bluetooth) {
            if (_base != null) volume.value = min(volume.value, _base!);
            _base = null;
            _phase = _Phase.normal;
            await _output(volume.value);
            return true;
          }
          _base ??= volume.value;
          final changed =
              old?.bluetooth != true ||
              old?.id != sample.id ||
              old?.address != sample.address;
          if (mode == Protection.fixed) {
            volume.value = min(volume.value, limit);
          } else if (changed) {
            final saved = remembered[sample.address];
            volume.value = volume.value == 0
                ? 0
                : saved == null
                ? min(0.15, volume.value)
                : min(saved, car ? 1.0 : threshold);
          }
          if (mode == Protection.smart && !car) {
            volume.value = min(volume.value, threshold);
          }
          if (!_allowed(sample)) return _block(sample);
          _phase = _Phase.ready;
          if (isPlaying()) startFade();
          return true;
        }
        previous = sample;
      }
    } catch (error) {
      debugPrint('Media route check failed: $error');
    }
    if (revision != _revision) return false;
    return _block(null);
  }

  bool _allowed(MediaOutput sample) {
    if (!sample.bluetooth) return true;
    if (sample.max <= 0 || sample.level < 0 || sample.level > sample.max) {
      return false;
    }
    return mode == Protection.fixed ||
        car ||
        sample.level * 100 <= Option.bluetoothThreshold.value * sample.max;
  }

  bool _block(MediaOutput? sample) {
    _revision++;
    _pending = null;
    _phase = _Phase.blocked;
    unawaited(_output(0));
    pause();
    warning(
      sample == null ||
              sample.max <= 0 ||
              sample.level < 0 ||
              sample.level > sample.max
          ? 'Playback paused. Check the audio output and volume, then press play.'
          : 'Bluetooth media volume is ${(100 * sample.level / sample.max).ceil()}%. Lower it to ${Option.bluetoothThreshold.value}% or less, then press play.',
    );
    return false;
  }

  Future<bool> prepare({String? autoplayAddress}) async {
    if (mode == Protection.off && autoplayAddress == null) return true;
    try {
      final pending = _pending;
      if (pending != null && !await pending) return false;
      final revision = _revision;
      final sample = await read();
      if (revision != _revision) return false;
      if (autoplayAddress != null &&
          (!sample.bluetooth ||
              sample.address != null && sample.address != autoplayAddress)) {
        return false;
      }
      if (mode == Protection.off) return true;
      final old = active.value;
      if (_phase == _Phase.blocked ||
          sample.bluetooth != (old?.bluetooth ?? false) ||
          sample.bluetooth &&
              (sample.id != old?.id || sample.address != old?.address)) {
        if (!await routeChanged()) return false;
        final latest = active.value;
        if (latest == null ||
            latest.bluetooth != sample.bluetooth ||
            latest.address != sample.address ||
            latest.id != sample.id) {
          return false;
        }
      } else if (!_allowed(sample)) {
        return _block(sample);
      }
      return true;
    } catch (error) {
      return _block(null);
    }
  }

  void startFade() {
    if (_phase != _Phase.ready) return;
    _phase = _Phase.fading;
    unawaited(_ramp(_revision));
  }

  Future<void> _ramp(int revision) async {
    try {
      for (var i = 1; i <= 20; i++) {
        await delay(const Duration(milliseconds: 60));
        if (revision != _revision || _disposed) return;
        if (i == 1 || i % 4 == 0) {
          final sample = await read();
          if (revision != _revision) return;
          if (sample.id != active.value?.id ||
              sample.address != active.value?.address ||
              !sample.bluetooth) {
            unawaited(routeChanged());
            return;
          }
          if (!_allowed(sample)) {
            _block(sample);
            return;
          }
        }
        await _output(volume.value * i / 20);
      }
      if (revision == _revision) {
        _phase = _Phase.normal;
      }
    } catch (error) {
      if (revision == _revision) _block(null);
    }
  }
}
