import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunomize/data/services/device_transfer.dart';
import 'package:tunomize/domain/models/track.dart';

void main() {
  test(
    'only unambiguous matches can replace a local song after verification',
    () async {
      final dir = await Directory.systemTemp.createTemp();
      addTearDown(() => dir.delete(recursive: true));
      final target = await File('${dir.path}/Song.mp3').writeAsString('old');
      final source = await File('${dir.path}/new.mp3').writeAsString('new');
      Track track(File f) => Track(
        path: f.path,
        title: 'song',
        artist: 'a',
        duration: Duration.zero,
      );
      final hash = (await SongIndex.build([
        track(source),
      ], (_) {})).songs.single.hash;
      final song = SharedSong(hash, 'song', 3, 'song.mp3');
      final local = track(target);
      expect(replacementTargets([song], [local], [local]), isEmpty);
      expect(replacementTargets([song, song], [local], []), isEmpty);
      expect(
        replacementTargets(
          [song],
          [local, track(File('${dir.path}/other/Song.mp3'))],
          [],
        ),
        isEmpty,
      );
      final renamed = SharedSong.read(
        (await SongIndex.build([track(source)], (_) {})).songs.single.toJson(),
      );
      expect(
        replacementTargets([renamed], [local], [])[hash]?.path,
        target.path,
      );
      expect(replacementTargets([song, renamed], [local], []), isEmpty);
      final dest = replacementTargets([song], [local], [])[hash]!;
      await source.writeAsString('bad');
      await expectLater(replaceSong(source, dest, song), throwsFormatException);
      expect(await target.readAsString(), 'old');
      await source.writeAsString('new');
      await replaceSong(source, dest, song);
      expect(await target.readAsString(), 'new');
      expect(await dir.list().length, 2);
    },
  );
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
      index.data['manifest'] = () async => Uint8List.fromList([1, 2, 3]);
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
      expect(receiver.hasData, isTrue);
      await expectLater(
        other.data('manifest', 10),
        throwsA(isA<HttpException>()),
      );
      expect(await receiver.data('manifest', 10), [1, 2, 3]);
      await expectLater(receiver.data('manifest', 2), throwsFormatException);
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
      await File('${dir.path}/.tunomize-${song.hash}.part').writeAsString('ab');
      await receiver.receive(song, dir, (_) {}, (f) => saveSong(f, dir, song));
      expect(await file.readAsString(), 'abc');
      expect(await File('${dir.path}/music (1).mp3').readAsString(), 'abc');
      await file.writeAsString('xyz');
      await expectLater(
        receiver.receive(song, dir, (_) {}, (f) async => fail('corrupt')),
        throwsFormatException,
      );
      expect(await dir.list().length, 2);
      final returning = Completer<TransferClient>();
      host.returnTransfer = returning.complete;
      await receiver.library();
      expect(receiver.canReturn, true);
      final reverse = await TransferHost.open(
        receiver.localAddress!,
        index,
        (_) async => false,
        (_) {},
      );
      addTearDown(reverse.close);
      await receiver.done(reverse: reverse);
      final peer = await returning.future.timeout(const Duration(seconds: 5));
      addTearDown(peer.close);
      expect((await peer.library()).single.hash, song.hash);
      expect(await peer.data('manifest', 10), [1, 2, 3]);
      await peer.done();
    },
  );
}
