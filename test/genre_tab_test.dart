import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'package:tunomize/ui/collection/widgets/collection_screen.dart';
import 'package:tunomize/ui/core/track_list_item_widget.dart';
import 'package:tunomize/ui/playlists/playlist_view_model.dart';

class _Library extends Fake with ChangeNotifier implements CollectionViewModel {
  @override
  final tracks = <Track>[];
  String? removed;
  @override
  Future<int> deleteGenre(String name) async {
    removed = name;
    return 0;
  }

  List<Track>? queue;
  int? index;
  @override
  Future<void> selectTrack(int index, {List<Track>? source}) async {
    queue = source;
    this.index = index;
  }

  @override
  Future<Uint8List?> loadTrackArtwork(Track track) async => null;
}

class _Playlists extends Fake with ChangeNotifier implements PlaylistViewModel {
  @override
  bool isLiked(Track track) => false;
}

void main() {
  for (final width in [800.0, 360.0]) {
    testWidgets('Genre filtering and playback at width $width', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      Track song(String title, List<String>? genres) => Track(
        title: title,
        path: title,
        artist: 'Artist',
        duration: Duration.zero,
        genres: genres,
      );
      final library = _Library()
        ..tracks.addAll([
          song('Other', null),
          song('First', ['Jazz']),
          song('Second', [' jazz ', 'Rock']),
          song('Third', ['Rock']),
        ]);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ListenableProvider<CollectionViewModel>.value(value: library),
            ListenableProvider<PlaylistViewModel>.value(value: _Playlists()),
          ],
          child: const MaterialApp(home: CollectionScreen(tab: 3)),
        ),
      );
      final rows = find.byType(TrackListItemWidget);
      expect(rows, findsNothing);
      expect(find.byType(CheckboxListTile), findsNWidgets(2));
      Future<void> tap(String text) async {
        await tester.tap(find.text(text));
        await tester.pumpAndSettle();
      }

      await tester.tap(find.byTooltip('Delete Jazz'));
      await tester.pumpAndSettle();
      expect(find.textContaining('from 2 songs'), findsOneWidget);
      await tap('Cancel');
      expect(library.removed, isNull);
      await tester.tap(find.byTooltip('Delete Jazz'));
      await tester.pumpAndSettle();
      await tap('Delete genre');
      expect(library.removed, 'Jazz');
      await tap('Jazz');
      expect(rows, findsNWidgets(2));
      await tester.enterText(find.byType(TextField), 'RO');
      await tester.pumpAndSettle();
      expect(find.text('Jazz'), findsNothing);
      await tap('Rock');
      expect(rows, findsNWidgets(3));
      await tap('AND');
      expect(rows, findsOneWidget);
      expect(find.text('Second'), findsOneWidget);
      await tester.tapAt(tester.getTopLeft(rows) + const Offset(12, 40));
      await tester.pumpAndSettle();
      expect(library.queue, [library.tracks[2]]);
      expect(library.index, 0);
      await tap('OR');
      expect(rows, findsNWidgets(3));
      await tap('Clear (2)');
      expect(rows, findsNothing);
    });
  }
}
