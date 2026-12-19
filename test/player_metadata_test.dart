import 'dart:typed_data';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'package:tunomize/ui/core/edit_track_dialog_widget.dart';
import 'package:tunomize/ui/player/widgets/player_metadata.dart';

class _Library extends Fake with ChangeNotifier implements CollectionViewModel {
  @override
  List<Track> get tracks => [];
  @override
  List<String> get artistNames => [];
  @override
  List<String> get albumNames => [];
  @override
  Future<Uint8List?> loadTrackArtwork(Track track) async => null;
}

void main() {
  testWidgets('cover edits the current song without expanding the player', (
    tester,
  ) async {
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
              onTap: () => fail('Expanded player'),
              child: PlayerCover(track: track, cover: null, size: 50),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(PlayerCover));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<EditTrackDialogWidget>(find.byType(EditTrackDialogWidget))
          .track,
      same(track),
    );
    expect(tester.takeException(), isNull);
  });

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
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(rect.center);
    await tester.pumpAndSettle();
    final context = tester.element(label);
    expect(
      DefaultTextStyle.of(context).style.color,
      Theme.of(context).colorScheme.primary,
    );
    expect(tester.getRect(label), rect);
  });
}
