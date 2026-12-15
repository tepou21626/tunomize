import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:tunomize/data/repositories/tracks_repository.dart';
import 'package:tunomize/data/services/artist_image_service.dart';
import 'package:tunomize/data/services/database_service.dart';
import 'package:tunomize/domain/models/artist.dart';
import 'package:tunomize/domain/models/track.dart';

class ArtistsRepository extends ChangeNotifier {
  ArtistsRepository({
    required TracksRepository tracksRepository,
    required DatabaseService databaseService,
    required ArtistImageService artistImageService,
  }) : _tracksRepository = tracksRepository,
       _databaseService = databaseService,
       _artistImageService = artistImageService {
    _tracksRepository.isInit.addListener(_onTracksChanged);
    if (_tracksRepository.isInit.value) _onTracksChanged();
  }

  final TracksRepository _tracksRepository;
  final DatabaseService _databaseService;
  final ArtistImageService _artistImageService;
  final Map<String, Uint8List> _images = {};
  final Set<String> _requestedImages = {};
  List<Artist> _artists = const [];
  bool _imageLoadInProgress = false;
  bool _reloadAfterImageLoad = false;
  bool _isFetchingImages = false;
  int _completedImageRequests = 0;
  int _totalImageRequests = 0;
  bool _disposed = false;

  List<Artist> get artists => _artists;
  bool get isFetchingImages => _isFetchingImages;
  int get completedImageRequests => _completedImageRequests;
  int get totalImageRequests => _totalImageRequests;

  Artist? artistByName(String name) {
    final key = name.trim().toLowerCase();
    for (final artist in _artists) {
      if (artist.name.toLowerCase() == key) return artist;
    }
    return null;
  }

  void refresh() => _onTracksChanged();

  Future<bool> updateArtist({
    required Artist artist,
    required String newName,
    Uint8List? image,
  }) async {
    final normalizedName = newName.trim();
    if (normalizedName.isEmpty) return false;
    final oldKey = artist.name.toLowerCase();
    final newKey = normalizedName.toLowerCase();
    if (oldKey != newKey && _artists.any((item) => item.name.toLowerCase() == newKey)) {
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
    _requestedImages.remove(oldKey);
    final updatedImage = image ?? previousImage;
    if (updatedImage != null) _images[newKey] = updatedImage;
    _requestedImages.remove(newKey);
    _rebuildArtists();
    notifyListeners();
    if (updatedImage == null) unawaited(_loadCachedAndFetchMissingImages());
    return true;
  }

  void _onTracksChanged() {
    if (!_tracksRepository.isInit.value || _disposed) return;
    _rebuildArtists();
    notifyListeners();
    if (_imageLoadInProgress) {
      _reloadAfterImageLoad = true;
      return;
    }
    unawaited(_loadCachedAndFetchMissingImages());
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
      ..sort((a, b) => names[a]!.toLowerCase().compareTo(names[b]!.toLowerCase()));
    _artists = [
      for (final key in keys)
        Artist(name: names[key]!, songs: List.unmodifiable(groups[key]!), image: _images[key]),
    ];
  }

  Future<void> _loadCachedAndFetchMissingImages() async {
    if (_imageLoadInProgress || _disposed) return;
    _imageLoadInProgress = true;
    try {
      final cached = await _databaseService.getArtistImages();
      for (final entry in cached.entries) {
        final image = entry.value;
        if (image != null) _images[entry.key.toLowerCase()] = image;
      }
      if (_disposed) return;
      _rebuildArtists();
      notifyListeners();

      final missing = _artists
          .where((artist) => !_images.containsKey(artist.name.toLowerCase()))
          .where((artist) => _requestedImages.add(artist.name.toLowerCase()))
          .toList();
      if (missing.isEmpty) return;

      _isFetchingImages = true;
      _completedImageRequests = 0;
      _totalImageRequests = missing.length;
      notifyListeners();

      // Keep requests modest while still allowing the grid to update as each
      // artist image arrives.
      for (var start = 0; start < missing.length; start += 3) {
        final batch = missing.skip(start).take(3);
        await Future.wait(batch.map(_fetchAndCacheImage));
      }
    } catch (error) {
      debugPrint('Could not load artist artwork: $error');
    } finally {
      if (!_disposed) {
        _imageLoadInProgress = false;
        _isFetchingImages = false;
        notifyListeners();
        if (_reloadAfterImageLoad) {
          _reloadAfterImageLoad = false;
          unawaited(_loadCachedAndFetchMissingImages());
        }
      }
    }
  }

  Future<void> _fetchAndCacheImage(Artist artist) async {
    final key = artist.name.toLowerCase();
    try {
      final image = await _artistImageService.fetchArtistImage(artist.name);
      final artistStillExists = _artists.any(
        (item) => item.name == artist.name,
      );
      if (image != null &&
          !_disposed &&
          artistStillExists &&
          !_images.containsKey(key)) {
        await _databaseService.cacheArtistImage(artist.name, image);
        _images[key] = image;
        _rebuildArtists();
      }
    } catch (error) {
      debugPrint('Could not fetch artwork for ${artist.name}: $error');
    } finally {
      if (!_disposed) {
        _completedImageRequests++;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _tracksRepository.isInit.removeListener(_onTracksChanged);
    _artistImageService.close();
    super.dispose();
  }
}
