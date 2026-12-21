import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tunomize/data/services/lrclib.dart';
import 'package:tunomize/ui/player/widgets/lyrics_search.dart';

void main() {
  const json = {'content-type': 'application/json; charset=utf-8'};
  test('search filters plain lyrics and loads only selected ID', () async {
    final api = LrcLib(
      client: MockClient((r) async {
        expect(r.headers['user-agent'], contains('Tunomize'));
        if (r.url.path == '/api/v2/search') {
          expect(r.url.queryParameters['q'], 'A & B');
          return http.Response(
            '[{"id":1,"trackName":"A","artistName":"B","hasSyncedLyrics":false},{"id":2,"trackName":"A","artistName":"B","hasSyncedLyrics":true}]',
            200,
            headers: json,
          );
        }
        expect(r.url.path, '/api/get/2');
        return http.Response(
          '{"syncedLyrics":"[00:01]test"}',
          200,
          headers: json,
        );
      }),
    );
    final result = await api.search('A & B');
    expect(result.single.id, 2);
    final document = await api.fetch(result.single.id);
    expect(document.lines.single.text, 'test');
    expect(document.source, '[00:01]test');
  });
  test('429 without a retry header still explains the rate limit', () async {
    final api = LrcLib(client: MockClient((_) async => http.Response('', 429)));
    await expectLater(api.fetch(1), throwsA(isA<LyricsError>()));
    expect(api.cooldown, contains('rate limit'));
  });
  test('503 honors HTTP date across endpoints', () async {
    var now = DateTime.utc(2026);
    var calls = 0;
    final api = LrcLib(
      now: () => now,
      client: MockClient((r) async {
        calls++;
        return http.Response(
          '',
          503,
          headers: {
            'retry-after': HttpDate.format(
              now.add(const Duration(seconds: 20)),
            ),
          },
        );
      }),
    );
    await expectLater(api.fetch(1), throwsA(isA<LyricsError>()));
    expect(api.cooldown, contains('503'));
    await expectLater(api.search('A'), throwsA(isA<LyricsError>()));
    expect(calls, 1);
    now = now.add(const Duration(seconds: 20));
    expect(api.cooldown, isNull);
  });
  test('rejects non JSON and malformed payloads', () async {
    for (final response in [
      http.Response('[]', 200),
      http.Response('{', 200, headers: json),
      http.Response('oops', 500),
    ]) {
      final api = LrcLib(client: MockClient((_) async => response));
      await expectLater(api.search('A'), throwsA(isA<LyricsError>()));
    }
  });
  testWidgets('rate limit is explicit and survives reopening', (tester) async {
    var calls = 0;
    var now = DateTime.utc(2026);
    final api = LrcLib(
      now: () => now,
      client: MockClient((_) async {
        calls++;
        return http.Response('slow down', 429, headers: {'retry-after': '30'});
      }),
    );
    Widget app() =>
        MaterialApp(home: Scaffold(body: LyricsSearch('Song', api)));
    await tester.pumpWidget(app());
    expect(calls, 0);
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('rate limit reached (HTTP 429)'),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(app());
    expect(find.textContaining('30 seconds'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    now = now.add(const Duration(seconds: 30));
    await tester.pump(const Duration(seconds: 1));
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNotNull,
    );
    expect(calls, 1);
  });
}
