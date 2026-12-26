import 'dart:io';
import 'package:tunomize/ui/core/artwork_editor.dart';
import 'cover_fixture.dart';
import 'package:tunomize/ui/core/track_artwork_widget.dart';
import 'package:flutter/foundation.dart';
import 'package:tunomize/ui/core/track_title_widget.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'package:tunomize/ui/core/edit_track_dialog_widget.dart';
import 'package:tunomize/ui/player/widgets/player_metadata.dart';

class _Library extends Fake with ChangeNotifier implements CollectionViewModel {
  bool locked = false;
  int attempts = 0;
  Uint8List? saved;
  @override
  Future<bool> writeFrontCover(Track track, Uint8List bytes) async {
    attempts++;
    if (locked) {
      throw FileSystemException(
        'Locked',
        track.path,
        const OSError('Sharing violation', 32),
      );
    }
    return true;
  }

  @override
  Future<void> saveArtwork(Track track, Uint8List bytes) async {
    saved = bytes;
  }

  @override
  List<Track> get tracks => [];
  @override
  List<String> get artistNames => [];
  @override
  List<String> get albumNames => [];
  @override
  Future<Uint8List?> loadTrackArtwork(Track track) async => null;
  @override
  Future<Uint8List?> loadEditorArtwork(Track track) async => null;
}

void main() {
  for (final locked in [false, true]) {
    testWidgets('cover-only save with invalid imported year, locked=$locked', (
      tester,
    ) async {
      final model = _Library()..locked = locked;
      final song = Track(
        title: 'Song',
        artist: 'Artist',
        path: 'song.mp3',
        year: DateTime(1),
        duration: Duration.zero,
      );
      final bytes = (await tester.runAsync(() => cover(Colors.blue)))!;
      await tester.pumpWidget(
        ChangeNotifierProvider<CollectionViewModel>.value(
          value: model,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => editPlayerTrack(context, song),
                  child: const Text('Edit'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      tester.widget<ArtworkEditor>(find.byType(ArtworkEditor)).onChanged(bytes);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      if (locked) {
        expect(find.textContaining('file is in use'), findsOneWidget);
        expect(model.saved, isNull);
        await tester.tap(find.text('Save in Tunomize only'));
        await tester.pumpAndSettle();
      }
      expect(model.attempts, 1);
      expect(model.saved, bytes);
      expect(find.byType(EditTrackDialogWidget), findsNothing);
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
  }
  testWidgets('Windows song titles reveal from the center and retract', (
    tester,
  ) async {
    final track = Track(
      title: 'Song',
      artist: 'Artist',
      path: 'song',
      duration: Duration.zero,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(child: TrackTitleWidget(track: track)),
        ),
      ),
    );
    final title = find.text('Song');
    final bounds = tester.getRect(title);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(bounds.center);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      tester
          .widget<FractionallySizedBox>(find.byType(FractionallySizedBox))
          .widthFactor,
      closeTo(.5, .01),
    );
    expect(tester.getRect(title), bounds);
    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(find.byType(FractionallySizedBox), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('mini player link lifts and settles without moving its target', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: PlayerLink('Artist', popOnHover: true, onTap: () {}),
          ),
        ),
      ),
    );
    final link = find.byType(PlayerLink);
    final bounds = tester.getRect(link);
    final label = find.text('Artist');
    final top = tester.getTopLeft(label).dy;
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(bounds.center);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    final midway = tester.getTopLeft(label).dy;
    expect(
      tester.binding.mouseTracker.debugDeviceActiveCursor(1),
      SystemMouseCursors.click,
    );
    expect(midway, lessThan(top));
    final underline = find.descendant(
      of: link,
      matching: find.byType(FractionallySizedBox),
    );
    double progress() =>
        tester.widget<FractionallySizedBox>(underline).widthFactor!;
    expect(progress(), inExclusiveRange(0.0, .3));
    await tester.pump(const Duration(milliseconds: 40));
    expect(progress(), closeTo(.5, .01));
    final line = tester.getRect(
      find.descendant(of: underline, matching: find.byType(Container)),
    );
    final text = tester.getRect(label);
    expect(line.center.dx, closeTo(text.center.dx, .01));
    expect(line.width, closeTo(text.width / 2, .1));
    await tester.pumpAndSettle();
    expect(progress(), 1);
    expect(tester.getTopLeft(label).dy, lessThan(midway));
    expect(tester.getRect(link), bounds);
    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(label).dy, top);
    expect(underline, findsNothing);
  });

  for (final row in [false, true]) {
    testWidgets(
      row
          ? 'row artwork plays the song once'
          : 'player artwork opens the editor',
      (tester) async {
        var plays = 0;
        final track = Track(
          title: 'Title',
          artist: 'Artist',
          path: 'track',
          duration: Duration.zero,
        );
        await tester.pumpWidget(
          ListenableProvider<CollectionViewModel>.value(
            value: _Library(),
            child: MaterialApp(
              home: Scaffold(
                body: InkWell(
                  onTap: () => plays++,
                  child: Center(
                    child: row
                        ? SongRowArtwork(track: track, colorIndex: 0)
                        : PlayerCover(
                            track: track,
                            cover: null,
                            size: 80,
                            popOnHover: true,
                          ),
                  ),
                ),
              ),
            ),
          ),
        );
        final cover = find.byType(row ? SongRowArtwork : PlayerCover);
        final artwork = find.descendant(
          of: cover,
          matching: find.byType(ClipRRect),
        );
        expect(find.byTooltip('Edit track'), findsNothing);
        final bounds = tester.getRect(cover);
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: Offset.zero);
        addTearDown(mouse.removePointer);
        await mouse.moveTo(bounds.center);
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(artwork).dx, lessThan(bounds.left));
        expect(tester.getCenter(artwork).dy, lessThan(bounds.center.dy));
        expect(tester.getRect(cover), bounds);
        await mouse.moveTo(Offset.zero);
        await tester.pumpAndSettle();
        expect(tester.getRect(artwork), bounds);
        await tester.tap(cover);
        await tester.pumpAndSettle();
        if (row) {
          expect(plays, 1);
          expect(find.byType(EditTrackDialogWidget), findsNothing);
          return;
        }
        expect(plays, 0);
        expect(
          tester
              .widget<EditTrackDialogWidget>(find.byType(EditTrackDialogWidget))
              .track,
          same(track),
        );
        final picture = find
            .descendant(
              of: find.byType(EditTrackDialogWidget),
              matching: find.byIcon(Icons.album_rounded),
            )
            .first;
        final label = find.text('Edit artwork');
        final pictureBounds = tester.getRect(picture);
        final labelBounds = tester.getRect(label);
        for (final target in [pictureBounds, labelBounds]) {
          await mouse.moveTo(target.center);
          await tester.pumpAndSettle();
          expect(
            tester.getRect(picture).width,
            greaterThan(pictureBounds.width),
          );
          expect(tester.getRect(label).top, lessThan(labelBounds.top));
          await mouse.moveTo(Offset.zero);
          await tester.pumpAndSettle();
          expect(tester.getRect(picture), pictureBounds);
          expect(tester.getRect(label), labelBounds);
        }
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets('metadata hover highlights text without changing its bounds', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(child: PlayerLink('Artist', onTap: () {})),
        ),
      ),
    );
    final label = find.text('Artist');
    final rect = tester.getRect(label);
    TextStyle style() => tester.widget<Text>(label).style!;
    final original = style().color;
    final weight = style().fontWeight ?? FontWeight.normal;
    final colors = Theme.of(tester.element(label)).colorScheme;
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(rect.center);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 248));
    expect(style().color, isNot(original));
    expect(style().color, isNot(colors.primary));
    expect(style().fontWeight!.value, greaterThan(weight.value));
    await tester.pumpAndSettle();
    expect(style().color, colors.primary);
    expect(style().fontWeight!.value, weight.value + 200);
    expect(style().decoration, TextDecoration.none);
    expect(
      tester.widget<InkWell>(find.byType(InkWell)).hoverColor,
      Colors.transparent,
    );
    expect(tester.getRect(label), rect);
    await mouse.moveTo(Offset.zero);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 383));
    expect(style().color, isNot(original));
    expect(
      style().fontWeight!.value,
      inExclusiveRange(weight.value, weight.value + 200),
    );
    await tester.pumpAndSettle();
    expect(style().color, original);
    expect(style().fontWeight, weight);
  });
}
