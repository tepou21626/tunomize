import 'library_scan.dart' show duplicateKey;
import 'dart:async';
import 'dart:typed_data';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'package:basic_utils/basic_utils.dart';
import 'package:crypto/crypto.dart';
import '../../domain/models/track.dart';

String _digest(List<int> bytes) => sha256.convert(bytes).toString();
String _secret() {
  final random = Random.secure();
  return base64Url.encode(List.generate(32, (_) => random.nextInt(256)));
}

(String, String, String) _identity() {
  final keys = CryptoUtils.generateRSAKeyPair(keySize: 2048);
  final key = keys.privateKey as RSAPrivateKey;
  final csr = X509Utils.generateRsaCsrPem(
    {'CN': 'Tunomize'},
    key,
    keys.publicKey as RSAPublicKey,
  );
  final cert = X509Utils.generateSelfSignedCertificate(key, csr, 1);
  final der = base64.decode(
    const LineSplitter()
        .convert(cert)
        .where((s) => !s.startsWith('---'))
        .join()
        .trim(),
  );
  return (cert, CryptoUtils.encodeRSAPrivateKeyToPem(key), _digest(der));
}

class SharedSong {
  final String hash, name;
  final int size;
  final String original;
  final String title, artist;
  const SharedSong(
    this.hash,
    this.name,
    this.size,
    this.original, {
    this.title = '',
    this.artist = '',
  });
  Map<String, Object> toJson() => {
    'hash': hash,
    'name': name,
    'size': size,
    'filename': original,
    'title': title,
    'artist': artist,
  };
  factory SharedSong.read(Map data) {
    final song = SharedSong(
      data['hash'] as String,
      data['name'] as String,
      data['size'] as int,
      data['filename'] as String,
      title: data['title'] as String? ?? '',
      artist: data['artist'] as String? ?? '',
    );
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(song.hash) ||
        song.size <= 0 ||
        song.name.length > 512 ||
        song.title.length > 512 ||
        song.artist.length > 512 ||
        song.original.length > 512) {
      throw const FormatException('Invalid song');
    }
    return song;
  }
  String get filename {
    var stem = original
        .replaceFirst(RegExp(r'\.mp3$', caseSensitive: false), '')
        .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1f]'), '_')
        .trim();
    if (stem.isEmpty ||
        stem.startsWith('.') ||
        RegExp(
          r'^(con|prn|aux|nul|com[0-9]|lpt[0-9]) *(\.|$)',
          caseSensitive: false,
        ).hasMatch(stem)) {
      stem = 'Track - $stem';
    }
    while (utf8.encode(stem).length > 220) {
      stem = String.fromCharCodes(stem.runes.take(stem.runes.length - 1));
    }
    return '$stem.mp3';
  }
}

class SongIndex {
  final data = <String, Future<Uint8List> Function()>{};
  final files = <String, File>{};
  final songs = <SharedSong>[];
  static Future<SongIndex> build(
    List<Track> tracks,
    void Function(int) progress,
  ) async {
    final index = SongIndex();
    for (final (i, track) in tracks.indexed) {
      progress(i);
      final file = File(track.path);
      if (!track.path.toLowerCase().endsWith('.mp3') || !await file.exists()) {
        continue;
      }
      final size = await file.length();
      if (size == 0) continue;
      final hash = await _hash(file.path);
      if (index.files.containsKey(hash)) continue;
      index.files[hash] = file;
      index.songs.add(
        SharedSong(
          hash,
          String.fromCharCodes(
            '${track.artist} - ${track.title}'.runes.take(256),
          ),
          size,
          file.uri.pathSegments.last,
          title: track.title.length <= 512 ? track.title : '',
          artist: track.artist.length <= 512 ? track.artist : '',
        ),
      );
    }
    return index;
  }
}

Future<String> _hash(String path) => Isolate.run(
  () async => (await sha256.bind(File(path).openRead()).first).toString(),
);

class TransferHost {
  void Function(TransferClient)? returnTransfer;
  String prepareReturn() {
    if (_token != null) throw StateError('Already paired');
    _token = 'Bearer ${_secret()}';
    return _token!;
  }

  final HttpServer _server;
  final String pin;
  final SongIndex index;
  final Future<bool> Function(String) approve;
  final void Function(String) status;
  String? _token;
  bool _pending = false;
  TransferHost._(this._server, this.pin, this.index, this.approve, this.status);
  int get port => _server.port;
  static Future<TransferHost> open(
    InternetAddress address,
    SongIndex index,
    Future<bool> Function(String) approve,
    void Function(String) status,
  ) async {
    final (cert, key, pin) = await Isolate.run(_identity);
    final context = SecurityContext()
      ..useCertificateChainBytes(utf8.encode(cert))
      ..usePrivateKeyBytes(utf8.encode(key));
    final server = await HttpServer.bindSecure(address, 0, context);
    final host = TransferHost._(server, pin, index, approve, status);
    server.idleTimeout = const Duration(seconds: 30);
    server.listen(host._handle, onError: (Object _) {});
    return host;
  }

  Future<void> close() async {
    await _server.close(force: true);
  }

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    try {
      final token = request.headers.value('authorization');
      final path = request.uri.path;
      response.statusCode = 403;
      if (request.method != 'GET' ||
          token == null ||
          !RegExp(r'^Bearer [a-zA-Z0-9_-]{43}=$').hasMatch(token)) {
        return;
      }
      if (path == '/v1/library' && _token == null && !_pending) {
        _pending = true;
        try {
          if (await approve(_code(token))) _token = token;
        } finally {
          _pending = false;
        }
      }
      if (token != _token) return;
      if (path == '/v1/library') {
        response.statusCode = 200;
        if (returnTransfer != null) {
          response.headers.set(
            'x-tunomize-peer',
            request.connectionInfo!.remoteAddress.address,
          );
        }
        if (returnTransfer != null) {
          response.headers.set('x-tunomize-sync', '1');
        }
        if (index.data.containsKey('manifest')) {
          response.headers.set('x-tunomize-data', '1');
        }
        response.headers.contentType = ContentType.json;
        response.add(utf8.encode(jsonEncode(index.songs)));
        status('Connected. Waiting for selection...');
      } else if (path.startsWith('/v1/data/')) {
        final read = index.data[path.substring('/v1/data/'.length)];
        if (read == null) return;
        final bytes = await read();
        response.statusCode = 200;
        response.contentLength = bytes.length;
        response.add(bytes);
      } else if (path.startsWith('/v1/song/')) {
        final file = index.files[path.substring(9)];
        if (file == null) return;
        final size = await file.length();
        final start =
            int.tryParse(request.headers.value('x-tunomize-offset') ?? '0') ??
            0;
        if (start < 0 || start >= size) return;
        response.contentLength = size - start;
        response.statusCode = start == 0 ? 200 : 206;
        if (start > 0) {
          response.headers.set(
            'content-range',
            'bytes $start-${size - 1}/$size',
          );
        }
        status('Sending ${file.uri.pathSegments.last}');
        await response.addStream(file.openRead(start));
      } else if (path == '/v1/done') {
        final callback = returnTransfer;
        final port = int.tryParse(request.headers.value('x-return-port') ?? '');
        final pin = request.headers.value('x-return-pin') ?? '';
        final key = request.headers.value('x-return-key') ?? '';
        final ip = request.connectionInfo?.remoteAddress.address;
        if (callback != null &&
            ip != null &&
            port != null &&
            port > 1023 &&
            port <= 65535 &&
            RegExp(r'^[a-f0-9]{64}$').hasMatch(pin) &&
            RegExp(r'^Bearer [a-zA-Z0-9_-]{43}=$').hasMatch(key)) {
          returnTransfer = null;
          final reverse = TransferClient('$ip:$port', pin).._token = key;
          response.statusCode = 200;
          await response.close();
          callback(reverse);
          await close();
          return;
        }
        response.statusCode = 200;
        status('Transfer complete.');
        await response.close();
        await close();
        return;
      }
    } catch (_) {
      status('Connection interrupted.');
    } finally {
      try {
        await response.close();
      } catch (_) {}
    }
  }
}

String _code(String token) =>
    _digest(utf8.encode(token)).substring(0, 8).toUpperCase();

class TransferClient {
  final HttpClient _http = HttpClient(context: SecurityContext());
  String _token = 'Bearer ${_secret()}';
  bool canReturn = false;
  InternetAddress? localAddress;
  final String address;
  String get code => _code(_token);
  TransferClient(this.address, String pin) {
    final parts = address.split(':');
    if (parts.length != 2 ||
        InternetAddress.tryParse(parts.first)?.type !=
            InternetAddressType.IPv4 ||
        (int.tryParse(parts.last) ?? 0) < 1 ||
        int.parse(parts.last) > 65535 ||
        !RegExp(r'^(?:[a-f0-9]{16}|[a-f0-9]{64})$').hasMatch(pin)) {
      throw const FormatException('Check the address and fingerprint.');
    }
    _http.findProxy = (_) => 'DIRECT';
    _http.connectionTimeout = const Duration(seconds: 12);
    _http.badCertificateCallback = (cert, host, port) =>
        _digest(cert.der).startsWith(pin);
  }
  void close() => _http.close(force: true);
  Future<HttpClientResponse> _get(
    String path, {
    int offset = 0,
    TransferHost? reverse,
  }) async {
    final request = await _http.getUrl(Uri.parse('https://$address/v1/$path'));
    request.followRedirects = false;
    if (reverse != null) {
      request.headers.set('x-return-port', reverse.port);
      request.headers.set('x-return-pin', reverse.pin);
      request.headers.set('x-return-key', reverse.prepareReturn());
    }
    if (offset > 0) request.headers.set('x-tunomize-offset', offset);
    request.headers.set('authorization', _token);
    final response = await request.close().timeout(const Duration(minutes: 2));
    if (response.statusCode != 200 &&
        !(offset > 0 && response.statusCode == 206)) {
      throw const HttpException('Transfer declined or unavailable.');
    }
    return response;
  }

  bool hasData = false;
  Future<Uint8List> data(String key, int limit) async {
    return _bytes(await _get('data/$key'), limit);
  }

  Future<Uint8List> _bytes(HttpClientResponse response, int limit) async {
    final buffer = BytesBuilder(copy: false);
    await for (final bytes in response.timeout(const Duration(seconds: 30))) {
      if (buffer.length + bytes.length > limit) {
        throw const FormatException('Library too large');
      }
      buffer.add(bytes);
    }
    return buffer.takeBytes();
  }

  Future<List<SharedSong>> library() async {
    final response = await _get('library');
    canReturn = response.headers.value('x-tunomize-sync') == '1';

    if (canReturn) {
      final peer = response.headers.value('x-tunomize-peer');
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: true,
      );
      localAddress = interfaces
          .expand((i) => i.addresses)
          .where((a) => a.address == peer)
          .firstOrNull;
      canReturn = localAddress != null;
    }
    hasData = response.headers.value('x-tunomize-data') == '1';
    final list =
        jsonDecode(utf8.decode(await _bytes(response, 32 * 1024 * 1024)))
            as List;
    final seen = <String>{};
    return list
        .map((e) => SharedSong.read(e as Map))
        .where((song) => seen.add(song.hash))
        .toList();
  }

  Future<void> done({TransferHost? reverse}) async {
    await (await _get('done', reverse: reverse)).drain<void>();
  }

  Future<void> receive(
    SharedSong song,
    Directory temp,
    FutureOr<void> Function(int) progress,
    Future<void> Function(File) publish,
  ) async {
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(song.hash)) {
      throw const FormatException('Invalid song');
    }
    final file = File('${temp.path}/.tunomize-${song.hash}.part');
    final type = await FileSystemEntity.type(file.path, followLinks: false);
    if (type == FileSystemEntityType.notFound) {
      await file.create(exclusive: true);
    } else if (type != FileSystemEntityType.file) {
      throw const FileSystemException('Invalid temporary file');
    }
    var keep = false;
    try {
      var count = await file.length();
      if (count >= song.size) count = 0;
      final response = await _get('song/${song.hash}', offset: count);
      if (response.statusCode == 200) count = 0;
      if (response.contentLength != song.size - count) {
        throw const FormatException('File size changed');
      }
      final sink = await file.open(
        mode: count == 0 ? FileMode.write : FileMode.append,
      );
      try {
        await for (final chunk in response.timeout(
          const Duration(seconds: 30),
        )) {
          count += chunk.length;
          await sink.writeFrom(chunk);
          await progress(count);
        }
      } finally {
        await sink.close();
      }
      if (count != song.size || await _hash(file.path) != song.hash) {
        throw const FormatException('Song failed verification');
      }
      await publish(file);
    } on IOException {
      keep = true;
      rethrow;
    } on TimeoutException {
      keep = true;
      rethrow;
    } finally {
      if (!keep && await file.exists()) await file.delete();
    }
  }
}

Future<void> saveSong(File source, Directory folder, SharedSong song) async {
  await folder.create(recursive: true);
  var i = 0;
  while (true) {
    final suffix = i == 0 ? '' : ' ($i)';
    final dest = File(
      '${folder.path}${Platform.pathSeparator}${song.filename.substring(0, song.filename.length - 4)}$suffix.mp3',
    );
    try {
      await dest.create(exclusive: true);
    } on FileSystemException {
      if (!await dest.exists()) rethrow;
      i++;
      continue;
    }
    try {
      await source.rename(dest.path);
    } catch (_) {
      await dest.delete();
      rethrow;
    }
    return;
  }
}

Map<String, File> replacementTargets(
  List<SharedSong> remote,
  List<Track> tracks,
  Iterable<Track> protectedTracks,
) {
  final local = <Object, List<File>>{};
  Iterable<Object> keys(String filename, String title, String artist) sync* {
    yield filename.toLowerCase();
    final key = duplicateKey(title, artist);
    if (key.$1.isNotEmpty && key.$2.isNotEmpty) yield key;
  }

  for (final track in tracks) {
    if (!track.path.toLowerCase().endsWith('.mp3')) continue;
    final file = File(track.path);
    for (final key in keys(
      file.uri.pathSegments.last,
      track.title,
      track.artist,
    )) {
      (local[key] ??= []).add(file);
    }
  }
  final excluded = protectedTracks.map((t) => t.path).toSet();
  final targets = <String, File>{};
  final claimed = <String>{};
  for (final song in remote) {
    final candidates = <String, File>{};
    for (final key in keys(song.original, song.title, song.artist)) {
      for (final file in local[key] ?? const <File>[]) {
        candidates[file.path] = file;
      }
    }
    for (final path in candidates.keys) {
      if (!claimed.add(path)) excluded.add(path);
    }
    if (candidates.length == 1) targets[song.hash] = candidates.values.single;
  }
  targets.removeWhere((_, file) => excluded.contains(file.path));
  return targets;
}

Future<void> replaceSong(File source, File target, SharedSong song) async {
  final before = await target.stat();
  if (!target.path.toLowerCase().endsWith('.mp3') ||
      await FileSystemEntity.type(target.path, followLinks: false) !=
          FileSystemEntityType.file) {
    throw FileSystemException('Invalid replacement target', target.path);
  }
  final dir = await target.parent.createTemp('.tunomize-');
  final staged = File('${dir.path}/incoming.mp3');
  try {
    await source.copy(staged.path);
    if (await _hash(staged.path) != song.hash) {
      throw const FormatException('Replacement failed verification');
    }
    final current = await target.stat();
    if (before.modified != current.modified || before.size != current.size) {
      throw FileSystemException(
        'Track changed during replacement',
        target.path,
      );
    }
    await staged.rename(target.path);
  } finally {
    if (await staged.exists()) await staged.delete();
    await dir.delete();
  }
}
