import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunomize/domain/models/album.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/core/track_info_widget.dart';

void main() {
  testWidgets('inherit missing genres from the edited album into the draft', (
    tester,
  ) async {
    Track song(String title, List<String> genres) => Track(
      title: title,
      artist: 'Band',
      path: title,
      duration: Duration.zero,
      genres: genres,
    );
    final original = song('Song', ['rock', 'Jazz']);
    final draft = original.clone();
    final album = Album(
      name: 'New',
      songs: [
        song('A', [' Rock ', 'Pop'])..tags = ['Focus', 'Drive'],
        song('B', ['pop', ' ', 'Soul']),
      ],
    );
    expect(album.genres, ['Rock', 'Pop', 'Soul']);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TrackInfoWidget(
              track: draft,
              originalTrack: original,
              formKey: GlobalKey<FormState>(),
              artistSuggestions: const [],
              albumSuggestions: const [],
              albumByName: (name) => name == 'New' ? album : null,
            ),
          ),
        ),
      ),
    );
    final button = find.text('Inherit genres from album');
    bool enabled() => tester
        .widget<TextButton>(
          find.ancestor(
            of: button,
            matching: find.byWidgetPredicate((w) => w is TextButton),
          ),
        )
        .enabled;
    expect(enabled(), isFalse);
    await tester.enterText(
      find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == 'Album',
      ),
      'New',
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(draft.genres, ['rock', 'Jazz', 'Pop', 'Soul']);
    expect(original.genres, ['rock', 'Jazz']);
    expect(find.text('rock, Jazz, Pop, Soul'), findsOneWidget);
    final tags = find.byWidgetPredicate(
      (w) =>
          w is TextField && w.decoration?.labelText?.startsWith('Tags') == true,
    );
    await tester.ensureVisible(tags);
    await tester.enterText(tags, ' focus, Night, FOCUS ');
    await tester.pumpAndSettle();
    final inherit = find.text('Inherit tags from album');
    await tester.ensureVisible(inherit);
    await tester.tap(inherit);
    await tester.pumpAndSettle();
    expect(draft.tags, ['focus', 'Night', 'Drive']);
    expect(original.tags, isEmpty);
    await tester.enterText(tags, '');
    await tester.pumpAndSettle();
    expect(draft.tags, isEmpty);
    expect(draft.genres, ['rock', 'Jazz', 'Pop', 'Soul']);
    expect(enabled(), isFalse);
  });
}
