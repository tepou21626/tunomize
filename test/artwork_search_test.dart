import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tunomize/data/services/artwork_search.dart';
import 'package:tunomize/ui/core/online_artwork_dialog.dart';

void main() {
  test('artist thumbnail is downloaded from TheAudioDB', () async {
    final service = ArtworkSearch(
      MockClient((r) async {
        if (r.url.host == 'www.theaudiodb.com') {
          expect(r.url.queryParameters['s'], 'A & B');
          return http.Response(
            '{"artists":[{"strArtistThumb":"https://example.org/a.jpg"}]}',
            200,
          );
        }
        return http.Response.bytes([1, 2], 200);
      }),
    );
    expect(await service.artist('A & B'), [1, 2]);
  });

  test('MusicBrainz album search skips missing covers', () async {
    final service = ArtworkSearch(
      MockClient((r) async {
        if (r.url.host == 'musicbrainz.org') {
          expect(
            r.url.queryParameters['query'],
            'release-group:"Wall" AND artist:"Band"',
          );
          return http.Response(
            '{"release-groups":[{"id":"a"},{"id":"b"}]}',
            200,
          );
        }
        return http.Response('image', r.url.path.contains('/b/') ? 200 : 404);
      }),
    );
    expect(
      await service.cover(album: 'Wall', artist: 'Band'),
      utf8.encode('image'),
    );
  });

  test('tracks without albums use recording releases', () async {
    final service = ArtworkSearch(
      MockClient((r) async {
        if (r.url.path.endsWith('/recording')) {
          return http.Response(
            '{"recordings":[{"releases":[{"release-group":{"id":"abc"}}]}]}',
            200,
          );
        }
        expect(r.url.path, '/release-group/abc/front-1200');
        return http.Response('image', 200);
      }),
    );
    expect(await service.cover(title: 'Song'), utf8.encode('image'));
  });

  for (final status in [429, 500]) {
    test('reports HTTP $status', () async {
      final service = ArtworkSearch(
        MockClient((_) async => http.Response('', status)),
      );
      await expectLater(
        service.artist('Band'),
        throwsA(
          isA<ArtworkSearchError>().having(
            (e) => e.message,
            'message',
            contains(status == 429 ? 'rate limit exceeded' : 'HTTP 500'),
          ),
        ),
      );
    });
  }

  testWidgets('preview only returns artwork on confirmation', (tester) async {
    final image = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
    );
    Uint8List? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await showDialog<Uint8List>(
                context: context,
                builder: (_) => OnlineArtworkDialog(search: (_) async => image),
              );
            },
            child: const Text('Find'),
          ),
        ),
      ),
    );
    for (final action in ['Cancel', 'Close', 'Use artwork']) {
      await tester.tap(find.text('Find'));
      await tester.pump();
      // Native image decoding runs outside the fake widget clock.
      for (
        var i = 0;
        i < 100 && find.text("Use artwork").evaluate().isEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.text("Use artwork"), findsOneWidget);
      await tester.pumpAndSettle();
      expect(result, isNull);
      await tester.tap(
        action == 'Close' ? find.byTooltip(action) : find.text(action),
      );
      await tester.pumpAndSettle();
      expect(result, action == 'Use artwork' ? equals(image) : isNull);
    }
  });
}
