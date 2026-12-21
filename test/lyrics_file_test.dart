import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tunomize/data/services/lyrics_file.dart';
import 'package:tunomize/domain/lyrics.dart';
import 'package:tunomize/ui/player/widgets/lyrics_editor.dart';

void main() {
  test(
    'LRC saves beside a track, preserves source and requires replacement consent',
    () async {
      final dir = await Directory.systemTemp.createTemp('lyrics.');
      addTearDown(() => dir.delete(recursive: true));
      final audio = File.fromUri(dir.uri.resolve('song.live.mp3'));
      await audio.writeAsString('audio');
      final files = LyricsFile(audio.path);
      expect(files.name, 'song.live.lrc');
      final file = await files.target();
      const original = '[ar:Band]\n[offset:-100]\n[00:01][00:02]Café';
      await LyricsFile.write(file, LyricsDocument(original), replace: false);
      final loaded = await LyricsFile.read((await files.target()).openRead());
      expect(loaded.source, original);
      expect(loaded.lines.length, 2);
      final edited = LyricsDocument('[00:03.50]Edited');
      await expectLater(
        LyricsFile.write(file, edited, replace: false),
        throwsA(isA<FileSystemException>()),
      );
      expect(await file.readAsString(), original);
      await LyricsFile.write(file, edited, replace: true);
      expect(await file.readAsString(), edited.source);
      expect(await audio.readAsString(), 'audio');
    },
  );
  testWidgets('editor validates timestamps and previews edits', (tester) async {
    LyricsDocument? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showDialog<LyricsDocument>(
                  context: context,
                  builder: (_) => const LyricsEditor('[00:01]Original'),
                );
              },
              child: const Text('Edit'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(find.text('[00:01]Original'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Missing timing');
    await tester.tap(find.text('Preview'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Include a timestamp'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '[00:04]Changed');
    await tester.tap(find.text('Preview'));
    await tester.pumpAndSettle();
    expect(result!.lines.single.text, 'Changed');
  });
}
