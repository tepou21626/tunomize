import 'package:tunomize/data/services/options.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:tunomize/data/repositories/tracks_repository.dart';
import 'package:tunomize/data/services/database_service.dart';
import 'package:tunomize/domain/models/artist.dart';
import 'package:tunomize/domain/models/track.dart';

class ArtistsRepository extends ChangeNotifier {
  ArtistsRepository({
    required TracksRepository tracksRepository,
    required DatabaseService databaseService,
  }) : _tracksRepository = tracksRepository,
       _databaseService = databaseService {
    _tracksRepository.isInit.addListener(_onTracksChanged);
    if (_tracksRepository.isInit.value) _onTracksChanged();
  }

  final TracksRepository _tracksRepository;
  final DatabaseService _databaseService;
  final Map<String, Uint8List> _images = {};
  List<Artist> _artists = const [];
  bool _cacheLoaded = false;
  bool _imageLoadInProgress = false;
  bool _disposed = false;

  List<Artist> get artists => _artists;

  Artist? artistByName(String name) {
    final key = name.trim().toLowerCase();
    for (final artist in _artists) {
      if (artist.name.toLowerCase() == key) return artist;
    }
    return null;
  }

  void refresh() => _onTracksChanged();

  Future<void> reloadImages() async {
    _cacheLoaded = false;
    await _loadCachedImages();
  }

  Future<bool> updateArtist({
    required Artist artist,
    required String newName,
    Uint8List? image,
  }) async {
    final normalizedName = newName.trim();
    if (normalizedName.isEmpty) return false;
    final oldKey = artist.name.toLowerCase();
    final newKey = normalizedName.toLowerCase();
    if (oldKey != newKey &&
        _artists.any((item) => item.name.toLowerCase() == newKey)) {
      return false;
    }

    final previousImage = _images[oldKey] ?? artist.image;
    final saved = artist.name == normalizedName
        ? await _databaseService.updateArtistInfo(
            oldName: artist.name,
            newName: normalizedName,
            image: image,
          )
        : await _tracksRepository.updateArtistName(
            oldName: artist.name,
            newName: normalizedName,
            image: image,
          );
    if (!saved) return false;

    _images.remove(oldKey);
    final updatedImage = image ?? previousImage;
    if (updatedImage != null) _images[newKey] = updatedImage;
    _rebuildArtists();
    notifyListeners();
    return true;
  }

  void _onTracksChanged() {
    if (!_tracksRepository.isInit.value || _disposed) return;
    _rebuildArtists();
    notifyListeners();
    if (_cacheLoaded || _imageLoadInProgress) return;
    unawaited(_loadCachedImages());
  }

  void _rebuildArtists() {
    final groups = <String, List<Track>>{};
    final names = <String, String>{};
    for (final track in _tracksRepository.tracks) {
      final name = track.artist.trim();
      if (name.isEmpty) continue;
      final key = name.toLowerCase();
      names.putIfAbsent(key, () => name);
      groups.putIfAbsent(key, () => []).add(track);
    }

    final keys = groups.keys.toList()
      ..sort((a, b) => sortKey(names[a]!).compareTo(sortKey(names[b]!)));
    _artists = [
      for (final key in keys)
        Artist(
          name: names[key]!,
          songs: List.unmodifiable(groups[key]!),
          image: _images[key],
        ),
    ];
  }

  Future<void> _loadCachedImages() async {
    if (_imageLoadInProgress || _disposed) return;
    _imageLoadInProgress = true;
    try {
      if (!_cacheLoaded) {
        final cached = await _databaseService.getArtistImages();
        for (final entry in cached.entries) {
          final image = entry.value;
          if (image != null) _images[entry.key.toLowerCase()] = image;
        }
        _cacheLoaded = true;
      }
      if (_disposed) return;
      _rebuildArtists();
      notifyListeners();
    } catch (error) {
      debugPrint('Could not load cached artist artwork: $error');
    } finally {
      _imageLoadInProgress = false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _tracksRepository.isInit.removeListener(_onTracksChanged);
    super.dispose();
  }
}
