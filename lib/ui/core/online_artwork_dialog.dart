import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:tunomize/ui/core/dialog_heading.dart';
import 'package:tunomize/data/services/artwork_search.dart';

typedef ArtworkLookup = Future<Uint8List?> Function(ArtworkSearch service);

class OnlineArtworkDialog extends StatefulWidget {
  const OnlineArtworkDialog({super.key, required this.search});
  final ArtworkLookup search;

  @override
  State<OnlineArtworkDialog> createState() => _OnlineArtworkDialogState();
}

class _OnlineArtworkDialogState extends State<OnlineArtworkDialog> {
  final _client = http.Client();
  late final Future<Uint8List?> _result = _load();

  Future<Uint8List?> _load() async {
    try {
      final bytes = await widget
          .search(ArtworkSearch(_client))
          .timeout(const Duration(seconds: 25));
      if (bytes == null || !mounted) return null;
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: 96);
      try {
        (await codec.getNextFrame()).image.dispose();
      } finally {
        codec.dispose();
      }
      return bytes;
    } on ArtworkSearchError {
      rethrow;
    } on TimeoutException {
      throw const ArtworkSearchError(
        'Artwork search timed out. Please try again.',
      );
    } on http.ClientException {
      throw const ArtworkSearchError(
        'Artwork request failed. Check your connection and try again.',
      );
    } catch (_) {
      throw const ArtworkSearchError(
        'Could not read the artwork search result.',
      );
    } finally {
      _client.close();
    }
  }

  @override
  void dispose() {
    _client.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List?>(
    future: _result,
    builder: (context, snapshot) {
      final loading = snapshot.connectionState != ConnectionState.done;
      final bytes = snapshot.data;
      final error = snapshot.error;
      return AlertDialog(
        title: DialogHeading(
          Text(
            loading
                ? 'Searching online...'
                : bytes != null
                ? 'Artwork preview'
                : 'Search online',
          ),
        ),
        content: loading
            ? const Center(heightFactor: 1, child: CircularProgressIndicator())
            : bytes != null
            ? SizedBox(
                width: 320,
                height: 320,
                child: Image.memory(
                  bytes,
                  fit: BoxFit.contain,
                  cacheWidth: 800,
                  errorBuilder: (_, _, _) => const Center(
                    child: Text('Could not display the artwork preview.'),
                  ),
                ),
              )
            : Text(
                error is ArtworkSearchError
                    ? error.message
                    : 'No matching artwork found.',
              ),
        actions: [
          if (loading || bytes != null)
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
          if (bytes != null)
            FilledButton(
              onPressed: () => Navigator.pop(context, bytes),
              child: const Text('Use artwork'),
            ),
        ],
      );
    },
  );
}
