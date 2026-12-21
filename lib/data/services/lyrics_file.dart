import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:sqflite/sqflite.dart' as native;
import 'package:tunomize/domain/lyrics.dart';

class LyricsFile {
  LyricsFile(this.track);
  final String track;
  String get base => track.replaceFirst(RegExp(r'\.[^./\\]+$'), '');
  String get name => File('$base.lrc').uri.pathSegments.last;

  Future<File> privateCopy() async {
    final root = await native.getDatabasesPath();
    final key = sha256.convert(utf8.encode(track));
    return File('$root/lyrics/$key.lrc');
  }

  Future<File> target() async {
    if (Platform.isAndroid) {
      final local = await privateCopy();
      if (await local.exists()) return local;
    }
    final upper = File('$base.LRC');
    final lower = File('$base.lrc');
    return !await lower.exists() && await upper.exists() ? upper : lower;
  }

  static Future<LyricsDocument> read(Stream<List<int>> stream) async {
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in stream) {
      if (bytes.length + chunk.length > LyricsDocument.limit) {
        throw const FormatException();
      }
      bytes.add(chunk);
    }
    return LyricsDocument(utf8.decode(bytes.takeBytes()));
  }

  static Future<void> write(
    File file,
    LyricsDocument document, {
    required bool replace,
  }) async {
    await file.parent.create(recursive: true);
    final temp = await file.parent.createTemp('.tunomize-');
    try {
      final staged = File.fromUri(temp.uri.resolve('lyrics.lrc'));
      await staged.writeAsString(document.source, flush: true);
      if (!replace && await file.exists()) {
        throw FileSystemException('File already exists', file.path);
      }
      await staged.rename(file.path);
    } finally {
      try {
        await temp.delete(recursive: true);
      } on FileSystemException {
        /* Cleanup failure does not invalidate a save. */
      }
    }
  }
}
