import 'package:flutter_test/flutter_test.dart';
import 'package:tunomize/domain/lyrics.dart';
import 'package:tunomize/data/services/equalizer.dart';

void main() {
  test('LRC sorts repeated timestamps, applies offset and follows seeks', () {
    final lines = parseLyrics(
      '[ar:Band]\n[00:03.4][00:01.023]hello\n[00:02.00]world\n[00:75]bad\n[offset:+20]',
    );
    expect(lines.map((l) => l.time.inMilliseconds), [1003, 1980, 3380]);
    expect(lines.map((l) => l.text), ['hello', 'world', 'hello']);
    expect(lyricIndex(lines, const Duration(seconds: 4)), 2);
    expect(lyricIndex(lines, const Duration(milliseconds: 1980)), 1);
    expect(lyricIndex(lines, Duration.zero), -1);
  });
  test('LRC retains translations and timed silence', () {
    final lines = parseLyrics(
      '[00:00]Hi\n[00:00]Salut\n[00:03]\n[offset:-500]',
    );
    expect(lines.first.text, 'Hi\nSalut');
    expect(lines.last.time.inMilliseconds, 3500);
    expect(lines.last.text, isEmpty);
  });
  test('Flat bypasses filters and custom bands keep their sign', () {
    expect(PlaybackEq.filter(PlaybackEq.presets['Flat']!), isEmpty);
    expect(
      PlaybackEq.filter([3, 0, -2, 0, 0]),
      'equalizer=f=60:t=q:w=0.7:g=3,equalizer=f=910:t=q:w=0.7:g=-2',
    );
  });
}
