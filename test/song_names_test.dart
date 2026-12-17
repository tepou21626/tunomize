import 'package:flutter_test/flutter_test.dart';
import 'package:tunomize/data/services/file_service.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';

void main() {
  test('tags take priority and the Android index fills missing fields', () {
    expect(
      resolveTrackNames('a.mp3', ' Song ', 'Unkown Artist', [
        'Other',
        'Singer',
      ]),
      (title: 'Song', artist: 'Singer'),
    );
    expect(resolveTrackNames('a.mp3', ' ', 'Artist', ['Title', 'Other']), (
      title: 'Title',
      artist: 'Artist',
    ));
  });

  test('untagged songs use filenames without inventing numeric artists', () {
    expect(resolveTrackNames('/music/Band - Song.MP3', '', '<unknown>'), (
      title: 'Song',
      artist: 'Band',
    ));
    expect(resolveTrackNames('01 - Intro.mp3', null, null), (
      title: '01 - Intro',
      artist: 'Unknown Artist',
    ));
  });

  test('song order ignores case and leaves source order intact', () {
    final input = [
      for (final title in ['Zulu', 'alpha', 'Beta'])
        Track(title: title, artist: '', path: title, duration: Duration.zero),
    ];
    expect(sortedSongs(input).map((song) => song.title), [
      'alpha',
      'Beta',
      'Zulu',
    ]);
    expect(input.first.title, 'Zulu');
  });
}
