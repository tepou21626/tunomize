import 'preview_cache.dart';
import 'package:tunomize/data/services/options.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:tunomize/domain/lyrics.dart';

typedef LyricsMatch = ({
  int id,
  String title,
  String artist,
  String album,
  int seconds,
});

class LyricsError implements Exception {
  const LyricsError(this.message);
  final String message;
}

class LrcLib {
  LrcLib({this.client, DateTime Function()? now}) : now = now ?? DateTime.now;
  static final shared = LrcLib();
  final http.Client? client;
  final DateTime Function() now;
  DateTime? _until;
  String _reason = '';

  String? get cooldown {
    final left = _until?.difference(now()).inMilliseconds ?? 0;
    if (left <= 0) return null;
    return '$_reason Try again in ${(left / 1000).ceil()} seconds.';
  }

  Future<Object?> _get(String path, [Map<String, String>? query]) async {
    final wait = cooldown;
    if (wait != null) throw LyricsError(wait);
    if (Option.offline.enabled) {
      throw const LyricsError("Offline-only mode is enabled.");
    }
    final connection = client ?? http.Client();
    try {
      final response = await connection
          .get(
            Uri.https('lrclib.net', path, query),
            headers: {
              'User-Agent': 'Tunomize (https://github.com/tepou21626/tunomize)',
              'Accept': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 15));
      final status = response.statusCode;
      if (status == 429 || status == 503) {
        final header = response.headers['retry-after']?.trim() ?? '';
        final seconds = int.tryParse(header);
        final current = now();
        DateTime? until;
        try {
          until = seconds == null
              ? HttpDate.parse(header)
              : current.add(Duration(seconds: seconds));
        } on HttpException {
          until = null;
        }
        final reason = status == 429
            ? 'LRCLIB rate limit reached (HTTP 429). Too many requests.'
            : 'LRCLIB is temporarily unavailable (HTTP 503).';
        final deadline = until != null && until.isAfter(current)
            ? until
            : current.add(Duration(seconds: status == 429 ? 60 : 15));
        if (_until == null || deadline.isAfter(_until!)) {
          _until = deadline;
          _reason = reason;
        }
        throw LyricsError(cooldown ?? reason);
      }
      if (status != 200) {
        throw LyricsError(
          status == 404
              ? 'Lyrics not found on LRCLIB (HTTP 404).'
              : 'LRCLIB request failed (HTTP $status). Try again later.',
        );
      }
      final mime = response.headers['content-type']
          ?.split(';')
          .first
          .trim()
          .toLowerCase();
      if (mime != 'application/json' ||
          response.bodyBytes.length > 4 * 1024 * 1024) {
        throw const FormatException();
      }
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on TimeoutException {
      throw const LyricsError('LRCLIB took too long to respond. Try again.');
    } on FormatException {
      throw const LyricsError('LRCLIB returned an invalid response.');
    } on IOException {
      throw const LyricsError(
        'Cannot reach LRCLIB. Check your internet connection.',
      );
    } on http.ClientException {
      throw const LyricsError(
        'Cannot reach LRCLIB. Check your internet connection.',
      );
    } finally {
      if (client == null) connection.close();
    }
  }

  Future<List<LyricsMatch>> search(String query) async {
    final data = await _get('/api/v2/search', {'q': query.trim()});
    if (data is! List) {
      throw const LyricsError('Unexpected LRCLIB search response.');
    }
    final matches = <LyricsMatch>[];
    for (final row in data) {
      if (row case {
        'id': int id,
        'trackName': String title,
        'artistName': String artist,
        'hasSyncedLyrics': bool synced,
      }) {
        if (synced) {
          matches.add((
            id: id,
            title: title,
            artist: artist,
            album: row['albumName']?.toString() ?? '',
            seconds: row['duration'] is num
                ? (row['duration'] as num).round()
                : 0,
          ));
        }
      } else {
        throw const LyricsError('Unexpected LRCLIB search result.');
      }
    }
    return matches;
  }

  final cache = <int, LyricsDocument>{};
  Future<LyricsDocument> fetch(int id) async {
    if (cache.containsKey(id)) return cache[id]!;
    final saved = await PreviewCache.lyrics.read(id.toString());
    if (saved != null) {
      try {
        return LyricsDocument(utf8.decode(saved));
      } on FormatException {
        /* Fetch a new copy. */
      }
    }
    final data = await _get('/api/get/$id');
    if (data case {'syncedLyrics': String source}) {
      try {
        final doc = LyricsDocument(source);
        if (cache.length >= 30) cache.remove(cache.keys.first);
        await PreviewCache.lyrics.store(id.toString(), utf8.encode(source));
        return cache[id] = doc;
      } on FormatException catch (e) {
        throw LyricsError('Cannot load these lyrics. ${e.message}');
      }
    }
    throw const LyricsError(
      'This result has no usable synced lyrics. Choose another version.',
    );
  }
}
