import 'package:tunomize/data/services/options.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Looks up artist thumbnails through Wikipedia's public search API.
class ArtistImageService {
  final HttpClient _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 8)
    ..userAgent = 'Tunomize/1.0 (artist artwork lookup)';

  Future<Uint8List?> fetchArtistImage(String artist) async {
    try {
      final searchUri = Uri.https('en.wikipedia.org', '/w/api.php', {
        'action': 'query',
        'generator': 'search',
        'gsrsearch': '"$artist"',
        'gsrnamespace': '0',
        'gsrlimit': '1',
        'prop': 'pageimages',
        'piprop': 'thumbnail',
        'pithumbsize': '512',
        'format': 'json',
      });
      if (Option.offline.enabled) return null;
      final searchResponse = await _client
          .getUrl(searchUri)
          .then((request) => request.close())
          .timeout(const Duration(seconds: 8));
      if (searchResponse.statusCode != HttpStatus.ok) return null;

      final searchJson =
          jsonDecode(await searchResponse.transform(utf8.decoder).join())
              as Map<String, dynamic>;
      final pages = (searchJson['query'] as Map<String, dynamic>?)?['pages'];
      if (pages is! Map<String, dynamic> || pages.isEmpty) return null;

      final firstPage = pages.values.first as Map<String, dynamic>;
      final thumbnail = firstPage['thumbnail'] as Map<String, dynamic>?;
      final imageUrl = thumbnail?['source'] as String?;
      if (imageUrl == null) return null;

      if (Option.offline.enabled) return null;
      final imageResponse = await _client
          .getUrl(Uri.parse(imageUrl))
          .then((request) => request.close())
          .timeout(const Duration(seconds: 8));
      if (imageResponse.statusCode != HttpStatus.ok) return null;

      final bytes = await imageResponse
          .fold<BytesBuilder>(
            BytesBuilder(),
            (builder, chunk) => builder..add(chunk),
          )
          .then((builder) => builder.takeBytes())
          .timeout(const Duration(seconds: 8));
      if (bytes.isEmpty || bytes.length > 5 * 1024 * 1024) return null;
      return bytes;
    } catch (_) {
      return null;
    }
  }

  void close() => _client.close(force: true);
}
