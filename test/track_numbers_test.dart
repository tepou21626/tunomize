import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/core/track_info_widget.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunomize/data/services/file_service.dart';

void main() {
  testWidgets('track and disc numbers are optional positive integers', (
    tester,
  ) async {
    final original = Track(
      title: 'Song',
      artist: 'Band',
      path: 'song',
      duration: Duration.zero,
    );
    final draft = original.clone();
    final key = GlobalKey<FormState>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TrackInfoWidget(
              track: draft,
              originalTrack: original,
              formKey: key,
              artistSuggestions: const [],
              albumSuggestions: const [],
            ),
          ),
        ),
      ),
    );
    Finder field(String label) => find.byWidgetPredicate(
      (w) =>
          w is TextField &&
          (w.decoration?.labelText?.startsWith(label) ?? false),
    );
    await tester.enterText(field('Track #'), '0');
    await tester.enterText(field('Disc #'), '-1');
    expect(key.currentState!.validate(), isFalse);
    await tester.enterText(field('Track #'), '10');
    await tester.enterText(field('Disc #'), '2');
    expect(key.currentState!.validate(), isTrue);
    expect((draft.trackNumber, draft.discNumber), (10, 2));
    await tester.enterText(field('Disc #'), '');
    expect(key.currentState!.validate(), isTrue);
    expect(draft.discNumber, isNull);
  });
  test(
    'MP3 track and disc tags survive a batch scan and can be cleared',
    () async {
      // The tag library keeps Windows file handles open until process exit.
      final file = File('build/test-fixtures/track-numbers.mp3');
      file.parent.createSync(recursive: true);
      // Empty ID3v2.4 tag followed by silent MPEG-1 Layer III frames.
      file.writeAsBytesSync([
        ...'ID3'.codeUnits,
        4,
        0,
        0,
        0,
        0,
        0,
        0,
        for (var i = 0; i < 30; i++) ...[
          0xff,
          0xfb,
          0x90,
          0x00,
          ...List.filled(413, 0),
        ],
      ]);
      final files = FileService();
      final track = files.loadTrackDataFromPath(file.path)
        ..trackNumber = 10
        ..discNumber = 2;
      expect(files.editTrackMetadata(file.path, track), isTrue);
      final row = (await files.loadTrackMetadataBatch([file.path])).single;
      expect(row['trackNumber'], 10);
      expect(row['discNumber'], 2);
      final saved = files.loadTrackDataFromPath(file.path);
      expect(saved.trackNumber, 10);
      expect(saved.discNumber, 2);
      saved.trackNumber = null;
      saved.discNumber = null;
      expect(files.editTrackMetadata(file.path, saved), isTrue);
      final cleared = files.loadTrackDataFromPath(file.path);
      expect(cleared.trackNumber, isNull);
      expect(cleared.discNumber, isNull);
    },
  );
}
