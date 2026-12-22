import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunomize/data/services/device_transfer.dart';
import 'package:tunomize/domain/models/track.dart';

void main() {
  test(
    'HTTPS requires pin and approval, verifies contents and preserves existing files',
    () async {
      final dir = await Directory.systemTemp.createTemp();
      addTearDown(() => dir.delete(recursive: true));
      final file = await File('${dir.path}/music.mp3').writeAsString('abc');
      final track = Track(
        title: '../unsafe',
        artist: 'artist',
        duration: Duration.zero,
        path: file.path,
      );
      final index = await SongIndex.build([track, track], (_) {});
      expect(index.songs, hasLength(1));
      String? allowed;
      final host = await TransferHost.open(
        InternetAddress.loopbackIPv4,
        index,
        (code) async => code == allowed,
        (_) {},
      );
      addTearDown(host.close);
      TransferClient client(String pin) {
        final c = TransferClient('127.0.0.1:${host.port}', pin);
        addTearDown(c.close);
        return c;
      }

      await expectLater(
        client('0' * 16).library(),
        throwsA(isA<HandshakeException>()),
      );
      final other = client(host.pin);
      await expectLater(other.library(), throwsA(isA<HttpException>()));
      final receiver = client(host.pin.substring(0, 16));
      allowed = receiver.code;
      final song = (await receiver.library()).single;
      await expectLater(other.library(), throwsA(isA<HttpException>()));
      expect(song.filename, 'music.mp3');
      expect(
        const SharedSong('x', 'song', 1, '../bad.mp3').filename,
        isNot(contains('/')),
      );
      await expectLater(
        receiver.receive(
          song,
          dir,
          (_) => throw StateError('cancelled'),
          (f) async => fail('cancelled'),
        ),
        throwsStateError,
      );
      expect(await dir.list().length, 1);
      await receiver.receive(song, dir, (_) {}, (f) => saveSong(f, dir, song));
      expect(await file.readAsString(), 'abc');
      expect(await File('${dir.path}/music (1).mp3').readAsString(), 'abc');
      await file.writeAsString('xyz');
      await expectLater(
        receiver.receive(song, dir, (_) {}, (f) async => fail('corrupt')),
        throwsFormatException,
      );
      expect(await dir.list().length, 2);
      await receiver.done();
    },
  );
}
