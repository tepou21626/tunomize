import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/playlist.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'package:tunomize/ui/home/widgets/home_landing.dart';
import 'package:tunomize/ui/player/player_view_model.dart';
import 'package:tunomize/ui/playlists/playlist_view_model.dart';

class _Library extends Fake with ChangeNotifier implements CollectionViewModel {
  @override
  final tracks = <Track>[];
  @override
  Future<Uint8List?> loadTrackArtwork(Track track) async => null;
}

class _Lists extends Fake with ChangeNotifier implements PlaylistViewModel {
  @override
  final playlists = [const Playlist(id: 1, name: 'Drive', trackPaths: [])];
}

class _Player extends Fake with ChangeNotifier implements PlayerViewModel {
  @override
  final ValueNotifier<Track?> selectedTrack = ValueNotifier<Track?>(null);
  @override
  final ValueNotifier<TrackStatus> selectedTrackStatus = ValueNotifier(
    TrackStatus.PAUSED,
  );
  @override
  final selectedAlbumCover = ValueNotifier<Uint8List?>(null);
  @override
  void toggleTrackStatus() => selectedTrackStatus.value =
      selectedTrackStatus.value == TrackStatus.PLAYING
      ? TrackStatus.PAUSED
      : TrackStatus.PLAYING;
}

void main() {
  testWidgets('home links and playback motion on a narrow screen', (
    tester,
  ) async {
    final player = _Player();
    final library = _Library();
    int? page, playlist;
    Widget app(bool reduced) => MultiProvider(
      providers: [
        ChangeNotifierProvider<PlayerViewModel>.value(value: player),
        ChangeNotifierProvider<CollectionViewModel>.value(value: library),
        ChangeNotifierProvider<PlaylistViewModel>.value(value: _Lists()),
      ],
      child: MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduced),
          child: Scaffold(
            body: SizedBox(
              width: 360,
              child: HomeLanding(
                onNavigate: (i) => page = i,
                onPlaylist: (i) => playlist = i,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpWidget(app(false));
    await tester.tap(find.text('Settings'));
    await tester.tap(find.text('Drive'));
    expect(page, 2);
    expect(playlist, 1);
    library.tracks.add(
      Track(
        title: 'A very long song title for a small display',
        artist: 'Singer',
        path: 'a',
        duration: Duration.zero,
      ),
    );
    player.selectedTrack.value = library.tracks.first;
    await tester.pumpWidget(app(false));
    await tester.pumpAndSettle();
    expect(find.text('Daily picks'), findsOneWidget);
    await tester.tap(find.text('Resume'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('NOW PLAYING'), findsOneWidget);
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    await tester.tap(find.text('Pause'));
    await tester.pumpAndSettle();
    expect(find.text('PAUSED'), findsOneWidget);
    await tester.pumpWidget(app(true));
    await tester.tap(find.text('Resume'));
    await tester.pumpAndSettle();
    expect(find.text('NOW PLAYING'), findsOneWidget);
  });
}
