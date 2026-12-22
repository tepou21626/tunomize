import 'package:flutter/foundation.dart';
import 'package:tunomize/ui/core/indexed_scroll.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'package:tunomize/data/repositories/tracks_repository.dart';
import 'package:tunomize/data/repositories/playback_repository.dart';
import 'package:tunomize/data/repositories/albums_repository.dart';
import 'package:tunomize/data/repositories/artists_repository.dart';
import 'package:tunomize/domain/models/track.dart';
import 'dart:typed_data';
import 'package:audio_decode/audio_decode.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunomize/data/services/audio_profile.dart';
import 'package:tunomize/data/services/options.dart';
import 'package:tunomize/data/services/lrclib.dart';
import 'package:tunomize/data/services/artwork_search.dart';
import 'package:http/testing.dart';

class _Tracks extends Fake implements TracksRepository {
  @override
  final isInit = ValueNotifier(true);
  @override
  final playCountRevision = ValueNotifier(0);
  @override
  final tracks = [
    for (final title in ['The Boxer', 'Dreams'])
      Track(title: title, path: title, artist: '', duration: Duration.zero),
  ];
}

class _Albums extends Fake with ChangeNotifier implements AlbumsRepository {}

class _Artists extends Fake with ChangeNotifier implements ArtistsRepository {}

class _Playback extends Fake implements PlaybackRepository {}

void main() {
  test(
    'Songs refreshes its cached order and index when article sorting changes',
    () {
      final library = CollectionViewModel(
        tracksRepository: _Tracks(),
        artistsRepository: _Artists(),
        albumsRepository: _Albums(),
        playbackRepository: _Playback(),
      );
      addTearDown(library.dispose);
      final original = library.tracks;
      expect(original.first.title, 'Dreams');
      expect(titleInitial(original.last.title), 'T');
      options.values[Option.articles] = 1;
      expect(library.tracks.first.title, 'The Boxer');
      expect(titleInitial(library.tracks.first.title), 'B');
      expect(library.tracks, same(library.tracks));
      options.values[Option.articles] = 0;
      expect(library.tracks.first.title, 'Dreams');
      expect(titleInitial(library.tracks.last.title), 'T');
    },
  );

  tearDown(() => options.values.clear());
  test('article sorting is optional and matches whole words only', () {
    expect(sortKey('The Beatles'), 'the beatles');
    options.values[Option.articles] = 1;
    expect(sortKey(' The Beatles'), 'beatles');
    expect(sortKey('AN Example'), 'example');
    expect(sortKey('A Song'), 'song');
    expect(sortKey('Theatre'), 'theatre');
  });
  test('offline mode blocks requests before sending', () async {
    options.values[Option.offline] = 1;
    final client = MockClient((_) async => fail('Unexpected network request'));
    await expectLater(
      LrcLib(client: client).search('music'),
      throwsA(isA<LyricsError>()),
    );
    await expectLater(
      ArtworkSearch(client).artist('Band'),
      throwsA(isA<ArtworkSearchError>()),
    );
  });
  test('normalize loud passages and preserve a margin at both edges', () {
    final samples = Int16List(24000)..fillRange(8000, 16000, 16384);
    final pcm = PcmAudio(sampleRate: 8000, channels: 1, samples: samples);
    final result = measure([pcm]);
    expect(result.gain, closeTo(.2, .001));
    expect(result.intro, const Duration(milliseconds: 900));
    expect(result.outro, result.intro);
    samples.fillRange(0, samples.length, 0);
    expect(measure([pcm]), unchanged);
  });
}
