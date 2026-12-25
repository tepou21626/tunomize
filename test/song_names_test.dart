import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunomize/ui/core/track_info_widget.dart';
import 'package:tunomize/data/services/file_service.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';

void main() {
  testWidgets('genre suggestions fit one row and scroll beyond 120 pixels', (
    tester,
  ) async {
    final track = Track(
      title: 'Song',
      artist: 'Artist',
      path: 'song.mp3',
      duration: Duration.zero,
    );
    final draft = track.clone();
    final formKey = GlobalKey<FormState>();
    Future<void> showGenres(int count) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TrackInfoWidget(
              track: draft,
              originalTrack: track,
              formKey: formKey,
              albumSuggestions: const [],
              artistSuggestions: const [],
              genreSuggestions: List.generate(count, (i) => 'Genre $i'),
            ),
          ),
        ),
      ),
    );
    final picker = find
        .ancestor(
          of: find.text('Genre 0'),
          matching: find.byType(SingleChildScrollView),
        )
        .first;
    await showGenres(1);
    expect(
      tester.getSize(picker).height,
      tester.getSize(find.byType(FilterChip)).height,
    );
    await showGenres(80);
    expect(tester.getSize(picker).height, 120);
    final scroll = tester.widget<SingleChildScrollView>(picker).controller!;
    expect(scroll.position.maxScrollExtent, greaterThan(0));
  });

  testWidgets('track details show the local date and time added', (
    tester,
  ) async {
    final local = DateTime(2025, 6, 14, 15, 30);
    final track = Track(
      title: 'Song',
      artist: 'Artist',
      path: 'song.mp3',
      duration: Duration.zero,
      addedAt: local.toUtc(),
    );
    final draft = track.clone();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TrackInfoWidget(
              track: draft,
              genreSuggestions: const ['Rap', 'Jazz'],
              originalTrack: track,
              formKey: GlobalKey<FormState>(),
              artistSuggestions: const [],
              albumSuggestions: const [],
            ),
          ),
        ),
      ),
    );
    final context = tester.element(find.byType(TrackInfoWidget));
    final date = MaterialLocalizations.of(context).formatShortDate(local);
    final time = TimeOfDay.fromDateTime(local).format(context);
    expect(find.text('Date added  $date · $time'), findsOneWidget);
    await tester.tap(find.text('Rap'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Jazz'));
    await tester.pumpAndSettle();
    expect(draft.genres, ['Rap', 'Jazz']);
    expect(track.genres, isNull);
    expect(find.text('Rap, Jazz'), findsOneWidget);
  });

  test('tags take priority and the Android index fills missing fields', () {
    expect(
      resolveTrackNames('a.mp3', ' Song ', 'Unkown Artist', [
        'Other',
        'Singer',
      ]),
      (title: 'Song', artist: 'Singer'),
    );
    expect(resolveTrackNames('a.mp3', ' ', 'Artist', ['Title', 'Other']), (
      title: 'Title',
      artist: 'Artist',
    ));
  });

  test('untagged songs use filenames without inventing numeric artists', () {
    expect(resolveTrackNames('/music/Band - Song.MP3', '', '<unknown>'), (
      title: 'Song',
      artist: 'Band',
    ));
    expect(resolveTrackNames('01 - Intro.mp3', null, null), (
      title: '01 - Intro',
      artist: 'Unknown Artist',
    ));
  });

  test('song order ignores case and leaves source order intact', () {
    final input = [
      for (final title in ['Zulu', 'alpha', 'Beta'])
        Track(title: title, artist: '', path: title, duration: Duration.zero),
    ];
    expect(sortedSongs(input).map((song) => song.title), [
      'alpha',
      'Beta',
      'Zulu',
    ]);
    expect(input.first.title, 'Zulu');
  });
}
