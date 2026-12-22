import 'preview_cache.dart';
import 'package:tunomize/data/services/options.dart';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

class ArtworkSearchError implements Exception {
  const ArtworkSearchError(this.message);
  final String message;
}

class ArtworkSearch {
  ArtworkSearch(this.client);
  final http.Client client;
  static const _key = String.fromEnvironment(
    'THEAUDIODB_API_KEY',
    defaultValue: '123',
  );
  static DateTime _nextSearch = DateTime.fromMillisecondsSinceEpoch(0);

  Future<Uint8List?> _get(Uri uri, String source, {bool image = false}) async {
    if (image) {
      final cached = await PreviewCache.artwork.read(uri.toString());
      if (cached != null) return cached;
    }
    final request = http.Request('GET', uri)
      ..headers['User-Agent'] =
          'Tunomize/1.1 ( https://github.com/tepou21626/tunomize )';
    if (Option.offline.enabled) {
      throw const ArtworkSearchError("Offline-only mode is enabled.");
    }
    final response = await client.send(request);
    final status = response.statusCode;
    if (status != 200) {
      await response.stream.listen(null).cancel();
      if (status == 429 || (status == 503 && source == 'Cover Art Archive')) {
        throw ArtworkSearchError(
          '$source rate limit exceeded. Please try again later.',
        );
      }
      if (status == 503 && source == 'MusicBrainz') {
        throw const ArtworkSearchError(
          'MusicBrainz is busy or its rate limit was exceeded. Try again later.',
        );
      }
      if (image && status == 404) return null;
      throw ArtworkSearchError('$source request failed (HTTP $status).');
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.stream) {
      if (bytes.length + chunk.length > 8 * 1024 * 1024) {
        throw ArtworkSearchError('$source returned more than 8 MB.');
      }
      bytes.add(chunk);
    }
    if (bytes.isEmpty) {
      throw ArtworkSearchError('$source returned an empty response.');
    }
    final data = bytes.takeBytes();
    if (image) await PreviewCache.artwork.store(uri.toString(), data);
    return data;
  }

  Future<Map<String, dynamic>> _json(Uri uri, String source) async {
    final bytes = await _get(uri, source);
    return jsonDecode(utf8.decode(bytes!)) as Map<String, dynamic>;
  }

  Future<Uint8List?> artist(String name) async {
    if (name.trim().isEmpty) {
      throw const ArtworkSearchError('Enter an artist name first.');
    }
    final data = await _json(
      Uri.https('www.theaudiodb.com', '/api/v1/json/$_key/search.php', {
        's': name.trim(),
      }),
      'TheAudioDB',
    );
    if (!data.containsKey('artists')) {
      throw const ArtworkSearchError('Unexpected response from TheAudioDB.');
    }
    for (final artist in data['artists'] as List? ?? []) {
      final url = Uri.tryParse(artist['strArtistThumb'] ?? '');
      if (url?.scheme == 'https' && url!.host.isNotEmpty) {
        final result = await _get(url, 'TheAudioDB', image: true);
        if (result != null) return result;
      }
    }
    return null;
  }

  Future<Uint8List?> cover({
    String? album,
    String? title,
    String? artist,
  }) async {
    final recording = (album ?? '').trim().isEmpty;
    final name = (recording ? title : album)?.trim() ?? '';
    if (name.isEmpty) {
      throw const ArtworkSearchError('Enter an album or track title first.');
    }
    final type = recording ? 'recording' : 'release-group';
    String quote(String value) =>
        '"${value.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"';
    final query = [
      '$type:${quote(name)}',
      if (artist != null && artist.trim().isNotEmpty)
        'artist:${quote(artist.trim())}',
    ].join(' AND ');
    // MusicBrainz allows one search per second across all editors.
    final now = DateTime.now();
    final start = _nextSearch.isAfter(now) ? _nextSearch : now;
    _nextSearch = start.add(const Duration(seconds: 1));
    await Future<void>.delayed(start.difference(now));
    final data = await _json(
      Uri.https('musicbrainz.org', '/ws/2/$type', {
        'query': query,
        'fmt': 'json',
        'limit': '5',
      }),
      'MusicBrainz',
    );
    final matches = data['${type}s'] as List;
    final ids = <String>{};
    for (final match in matches) {
      if (recording) {
        for (final release in match['releases'] as List? ?? []) {
          final id = release['release-group']?['id'] as String?;
          if (id != null) ids.add(id);
        }
      } else {
        ids.add(match['id'] as String);
      }
    }
    for (final id in ids.take(5)) {
      final cover = await _get(
        Uri.https('coverartarchive.org', '/release-group/$id/front-1200'),
        'Cover Art Archive',
        image: true,
      );
      if (cover != null) return cover;
    }
    return null;
  }
}
