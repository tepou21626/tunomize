import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/album.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'package:tunomize/ui/collection/widgets/album_views.dart';

class _Collection extends Fake
    with ChangeNotifier
    implements CollectionViewModel {
  @override
  List<Track> get tracks => [];
  @override
  Album? albumByName(String name) => null;
  @override
  Future<Uint8List?> loadTrackArtwork(Track track) async => null;
  @override
  void closeAlbum() {}
}

void main() {
  testWidgets('album header scrolls when the player leaves only 80 pixels', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(852, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final album = Album(
      name: 'Album',
      songs: [
        Track(
          title: 'Song',
          artist: 'Artist',
          path: 'song',
          duration: Duration.zero,
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 80.1,
            child: ListenableProvider<CollectionViewModel>.value(
              value: _Collection(),
              child: AlbumDetailView(album: album),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final title = find.text('Album');
    final initial = tester.getTopLeft(title).dy;
    await tester.drag(title, const Offset(0, -50));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(title).dy, lessThan(initial));
  });
}
