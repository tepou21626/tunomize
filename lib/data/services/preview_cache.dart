import 'dart:io';
import 'dart:typed_data';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

/// Only disposable online previews live here. Saved edits use separate storage.
enum PreviewCache {
  artwork(32 * 1024 * 1024),
  lyrics(4 * 1024 * 1024);

  const PreviewCache(this.budget);
  final int budget;
  Future<Directory> get folder async => Directory(
    '${(await getApplicationCacheDirectory()).path}/tunomize-previews/$name',
  );
  Future<File> file(String key) async => File(
    '${(await folder).path}/${sha256.convert(utf8.encode(key))}.preview',
  );
  Future<Uint8List?> read(String key) async {
    try {
      final f = await file(key);
      if (await f.exists() && await f.length() <= budget) {
        return await f.readAsBytes();
      }
    } catch (_) {
      /* A missing cache must not block online searches. */
    }
    return null;
  }

  Future<int> usage({bool clear = false}) async {
    final dir = await folder;
    if (!await dir.exists()) return 0;
    int bytes = 0;
    await for (final entry in dir.list(followLinks: false)) {
      if (entry is File && entry.path.endsWith('.preview')) {
        if (clear) {
          await entry.delete();
        } else {
          bytes += await entry.length();
        }
      }
    }
    return bytes;
  }

  Future<void> store(String key, Uint8List bytes) async {
    if (bytes.length > budget) return;
    try {
      final dest = await file(key);
      await dest.parent.create(recursive: true);
      if (await usage() + bytes.length > budget) await usage(clear: true);
      final temp = File('${dest.path}.tmp');
      await temp.writeAsBytes(bytes);
      await temp.rename(dest.path);
    } catch (_) {
      /* Playback and editing work without a writable cache. */
    }
  }
}
