import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunomize/data/services/bluetooth_volume.dart';
import 'package:tunomize/data/services/options.dart';

MediaOutput output(
  String? address, {
  int level = 5,
  int max = 10,
  int id = 1,
  bool bluetooth = true,
}) => (bluetooth: bluetooth, address: address, id: id, level: level, max: max);

void main() {
  late BluetoothVolume guard;
  late MediaOutput route;
  late List<double> gains;
  late List<String> warnings;
  late int pauses;
  late Future<void> Function(Duration) wait;
  late Future<MediaOutput> Function() sample;
  setUp(() {
    route = output('headphones');
    gains = [];
    warnings = [];
    pauses = 0;
    wait = (_) async {};
    sample = () async => route;
    guard = BluetoothVolume(
      volume: ValueNotifier(1.0),
      apply: (v) async {
        gains.add(v);
      },
      pause: () {
        pauses++;
      },
      isPlaying: () => false,
      read: () => sample(),
      delay: (d) => wait(d),
      warning: warnings.add,
    );
  });
  tearDown(() {
    guard.dispose();
    options.values.clear();
  });

  test(
    'new route starts muted and fades to a conservative app level',
    () async {
      expect(await guard.prepare(), isTrue);
      expect(gains, [0]);
      expect(guard.volume.value, 0.15);
      guard.startFade();
      await Future<void>.delayed(Duration.zero);
      expect(gains.last, 0.15);
      expect(gains, orderedEquals(gains.toList()..sort()));
      expect(guard.savedVolume, 1);
    },
  );

  test('known car and headphones have separate remembered levels', () async {
    guard.cars.add('car');
    guard.remembered.addAll({'car': 0.95, 'headphones': 0.85});
    route = output('car', level: 10);
    expect(await guard.routeChanged(), isTrue);
    expect(guard.volume.value, 0.95);
    route = output('headphones', level: 7);
    expect(await guard.routeChanged(), isTrue);
    expect(guard.volume.value, 0.7);
    route = output(null, id: 3);
    expect(await guard.routeChanged(), isTrue);
    expect(guard.volume.value, 0.15);
  });

  test('high media level pauses and requires a safe retry', () async {
    route = output('headphones', level: 8);
    expect(await guard.prepare(), isFalse);
    expect(pauses, 1);
    expect(warnings.single, contains('80%'));
    expect(gains.every((v) => v == 0), isTrue);
    route = output('headphones', level: 6);
    expect(await guard.prepare(), isTrue);
    expect(gains.last, 0);
  });

  test('invalid levels are rejected even for a trusted car', () async {
    guard.cars.add('car');
    for (final level in [11, -1]) {
      route = output('car', level: level);
      expect(await guard.routeChanged(), isFalse);
      expect(gains.last, 0);
    }
  });

  test('rejects unstable routes and stale Bluetooth autoplay', () async {
    var n = 0;
    sample = () async => output('headphones', level: ++n % 2);
    expect(await guard.routeChanged(), isFalse);
    expect(pauses, 1);
    sample = () async => route;
    expect(await guard.prepare(autoplayAddress: 'car'), isFalse);
    route = output(null, bluetooth: false);
    expect(await guard.prepare(autoplayAddress: 'headphones'), isFalse);
  });

  test('fixed limit applies to subsequent volume changes', () async {
    options.values[Option.bluetoothProtection] = Protection.fixed.index;
    options.values[Option.bluetoothLimit] = 25;
    expect(await guard.routeChanged(), isTrue);
    guard.startFade();
    await Future<void>.delayed(Duration.zero);
    guard.adjust(0.95);
    expect(gains.last, 0.25);
    guard.adjust(0.05);
    expect(gains.last, 0.05);
  });

  test('off leaves user volume untouched', () async {
    options.values[Option.bluetoothProtection] = Protection.off.index;
    expect(await guard.routeChanged(), isTrue);
    expect(gains, [1]);
  });

  test('later handoff invalidates an earlier volume check', () async {
    final gate = Completer<void>();
    wait = (_) => gate.future;
    final old = guard.routeChanged();
    await Future<void>.delayed(Duration.zero);
    wait = (_) async {};
    expect(await guard.routeChanged(), isTrue);
    gate.complete();
    expect(await old, isFalse);
    expect(guard.volume.value, 0.15);
  });

  test('a late level jump during fade stops playback', () async {
    await guard.routeChanged();
    route = output('headphones', level: 10);
    guard.startFade();
    await Future<void>.delayed(Duration.zero);
    expect(pauses, 1);
    expect(gains.last, 0);
  });
}
