import 'dart:io';
import 'package:audio_metadata_reader/audio_metadata_reader.dart' as tags;
import 'package:tunomize/data/services/file_service.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'package:tunomize/ui/library_tools/library_health_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tunomize/domain/library_health.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/core/track_info_widget.dart';

Track song() => Track(
  title: 'Band',
  artist: 'Song',
  album: 'Record',
  duration: Duration.zero,
  path: r'C:\Music\01 - Band - Song.mp3',
);

class _Library extends ChangeNotifier implements CollectionViewModel {
  @override
  final tracks = [song()];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('only fill missing fields with consistent filename evidence', () {
    final t = song()
      ..title = 'Song'
      ..artist = 'Unknown Artist';
    expect(suggestedNames(t)?.artist, 'Band');
    t.title = 'Remix';
    expect(suggestedNames(t), isNull);
  });

  test('repair a disposable MP3 and preserve audio and album', () async {
    final dir = await Directory.systemTemp.createTemp('tunomize-health-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/Band - Song.mp3');
    final audio = [
      for (int i = 0; i < 30; i++) ...[
        255,
        251,
        144,
        0,
        ...List.filled(413, 0),
      ],
    ];
    await file.writeAsBytes(audio);
    tags.Id3v4Writer().write(
      file,
      tags.Mp3Metadata()
        ..songName = 'Band'
        ..bandOrOrchestra = 'Song'
        ..album = 'Record'
        ..year = 20200101,
    );
    final files = FileService();
    final t = files.loadTrackDataFromPath(file.path);
    expect(t.year, isNull);
    expect(await files.missingNameTags(file.path), false);
    suggestedSwap(t)!.apply(t);
    expect(await files.saveTrackMetadata(t.path, t), isTrue);
    final saved = files.loadTrackDataFromPath(t.path);
    expect(
      [saved.title, saved.artist, saved.album],
      ['Song', 'Band', 'Record'],
    );
    final bytes = await file.readAsBytes();
    expect(bytes.skip(bytes.length - audio.length), audio);
  });
  testWidgets('dashboard counts unique songs and opens swap evidence', (
    tester,
  ) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<CollectionViewModel>(
        create: (_) => _Library(),
        child: const MaterialApp(home: LibraryHealthScreen()),
      ),
    );
    expect(find.text('1 of 1 songs to review'), findsOneWidget);
    await tester.tap(find.text('Possible field swaps'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Suggested swap'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Possible field swaps'), findsOneWidget);
  });
  test(
    'swap suggestions require filename evidence and clear after correction',
    () {
      final track = song();
      for (final swap in FieldSwap.values) {
        final corrected = song();
        FieldSwap.titleArtist.apply(corrected);
        expect(suggestedSwap(corrected), isNull);
        swap.apply(corrected);
        expect(suggestedSwap(corrected), swap);
      }
      track.path = '01 - Song.mp3';
      expect(suggestedSwap(track), isNull);
    },
  );
  test('groups overlapping issues and keeps disc numbering separate', () {
    final a = song()
      ..trackNumber = 1
      ..genres = [' '];
    final b = song()
      ..trackNumber = 3
      ..artist = 'SONG'
      ..discNumber = 2;
    final result = inspectLibrary([a, b]);
    expect(result[HealthIssue.variants], [a, b]);
    expect(result[HealthIssue.genre], [a, b]);
    expect(result[HealthIssue.gaps], isNull);
    b.discNumber = 1;
    expect(inspectLibrary([a, b])[HealthIssue.gaps], [a, b]);
  });
  testWidgets('suggestion changes draft only and manual swaps refresh fields', (
    tester,
  ) async {
    final original = song(), draft = original.clone();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TrackInfoWidget(
              track: draft,
              originalTrack: original,
              formKey: GlobalKey<FormState>(),
              artistSuggestions: [],
              albumSuggestions: [],
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.textContaining('Filename suggests'));
    await tester.pumpAndSettle();
    expect(draft.title, 'Song');
    expect(draft.artist, 'Band');
    expect(original.title, 'Band');
    expect(find.textContaining('Filename suggests'), findsNothing);
    await tester.tap(find.text('Swap fields'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(FieldSwap.artistAlbum.label));
    await tester.pumpAndSettle();
    expect(draft.album, 'Band');
    expect(draft.artist, 'Record');
    expect(tester.takeException(), isNull);
  });
}
