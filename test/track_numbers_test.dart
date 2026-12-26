import 'dart:io';
import 'dart:typed_data';
import 'dart:convert';
import 'package:audio_metadata_reader/audio_metadata_reader.dart' as tags;
import 'package:tunomize/data/services/tag_file.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/core/track_info_widget.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunomize/data/services/file_service.dart';

class _ProtectedFile extends FileService {
  _ProtectedFile(this.allow);
  final bool allow;
  final requests = <String>[];
  int attempts = 0;

  @override
  Future<bool> requestTrackWrite(String path) async {
    requests.add(path);
    return allow;
  }

  @override
  bool editTrackMetadata(String filePath, Track track, {Uint8List? artwork}) {
    if (++attempts == 1) {
      throw FileSystemException(
        'Denied',
        filePath,
        const OSError('EACCES', 13),
      );
    }
    return super.editTrackMetadata(filePath, track, artwork: artwork);
  }
}

void main() {
  test('cover-only edit creates a tag on an untagged MP3', () async {
    final file = File('build/test-fixtures/untagged-edit.mp3');
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync([
      for (var i = 0; i < 30; i++) ...[
        0xff,
        0xfb,
        0x90,
        0,
        ...List.filled(413, 0),
      ],
    ]);
    final png = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII=',
    );
    final track = Track(
      title: 'Song',
      artist: 'Band',
      path: file.path,
      duration: Duration.zero,
    );
    final files = FileService();
    expect(
      await files.saveTrackMetadata(file.path, track, artwork: png),
      isTrue,
    );
    expect(await files.loadEmbeddedAlbumCover(file.path), png);
  });
  test(
    'MP3 front cover replaces the previous image without changing audio or back cover',
    () async {
      final file = File('build/test-fixtures/artwork-edit.mp3');
      file.parent.createSync(recursive: true);
      final audio = [
        for (var i = 0; i < 30; i++) ...[
          0xff,
          0xfb,
          0x90,
          0,
          ...List.filled(413, 0),
        ],
      ];
      final png = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII=',
      );
      file.writeAsBytesSync(audio);
      tags.Id3v4Writer().write(
        file,
        tags.Mp3Metadata()
          ..pictures = [
            tags.Picture(png, 'image/png', tags.PictureType.coverBack),
            tags.Picture(
              Uint8List.fromList([1, 2, 3]),
              'image/jpeg',
              tags.PictureType.coverFront,
            ),
          ],
      );
      final files = _ProtectedFile(true);
      expect(await files.loadEmbeddedAlbumCover(file.path), [1, 2, 3]);
      final track = files.loadTrackDataFromPath(file.path)..album = 'New album';
      expect(
        await files.saveTrackMetadata(file.path, track, artwork: png),
        isTrue,
      );
      expect(files.requests, [file.path]);
      expect(await files.loadEmbeddedAlbumCover(file.path), png);
      expect(files.loadTrackDataFromPath(file.path).album, 'New album');
      final jpeg = Uint8List.fromList([
        0xff,
        0xd8,
        0xff,
        0xe0,
        ...List.filled(500, 1),
        0xff,
        0xd9,
      ]);
      expect(
        await files.saveTrackMetadata(file.path, track, artwork: jpeg),
        isTrue,
      );
      final pictures = withTagFile(
        file,
        (f) => tags.readMetadata(f, getImage: true).pictures,
      );
      expect(pictures, hasLength(2));
      expect(pictures.first.pictureType, tags.PictureType.coverFront);
      expect(pictures.first.mimetype, 'image/jpeg');
      expect(pictures.first.bytes, jpeg);
      expect(pictures.last.pictureType, tags.PictureType.coverBack);
      expect(pictures.last.bytes, png);
      expect(await files.saveFrontCover(file.path, png), isTrue);
      expect(await files.loadEmbeddedAlbumCover(file.path), png);
      expect(files.loadTrackDataFromPath(file.path).album, 'New album');
      final bytes = file.readAsBytesSync();
      final size = bytes.sublist(6, 10).fold<int>(0, (v, b) => (v << 7) | b);
      expect(bytes.sublist(10 + size), audio);
    },
  );
  test('declining write access stops the edit before a second write', () async {
    final files = _ProtectedFile(false);
    final track = Track(
      title: 'Song',
      artist: 'Band',
      path: 'song.mp3',
      duration: Duration.zero,
    );
    await expectLater(
      files.saveTrackMetadata(track.path, track),
      throwsA(isA<FileSystemException>()),
    );
    expect(files.attempts, 1);
    expect(files.requests, [track.path]);
  });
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
      final files = _ProtectedFile(true);
      final track = files.loadTrackDataFromPath(file.path)
        ..album = 'Updated album'
        ..trackNumber = 10
        ..discNumber = 2;
      expect(await files.saveTrackMetadata(file.path, track), isTrue);
      expect(files.requests, [file.path]);
      expect(files.attempts, 2);
      final row = (await files.loadTrackMetadataBatch([file.path])).single;
      expect(row['trackNumber'], 10);
      expect(row['discNumber'], 2);
      final saved = files.loadTrackDataFromPath(file.path);
      expect(saved.album, 'Updated album');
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
