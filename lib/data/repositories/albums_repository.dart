import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:tunomize/data/repositories/tracks_repository.dart';
import 'package:tunomize/data/services/database_service.dart';
import 'package:tunomize/data/services/file_service.dart';
import 'package:tunomize/domain/models/album.dart';
import 'package:tunomize/domain/models/track.dart';

class AlbumsRepository extends ChangeNotifier {
  AlbumsRepository({
    required TracksRepository tracksRepository,
    required DatabaseService databaseService,
    required FileService fileService,
  }) : _tracksRepository = tracksRepository,
       _databaseService = databaseService,
       _fileService = fileService {
    _tracksRepository.isInit.addListener(_onTracksChanged);
    if (_tracksRepository.isInit.value) _onTracksChanged();
  }

  final TracksRepository _tracksRepository;
  final DatabaseService _databaseService;
  final FileService _fileService;
  final Map<String, Uint8List> _images = {};
  final Set<String> _requestedImages = {};
  final Map<String, Future<Uint8List?>> _albumArtworkRequests = {};
  final Map<String, Future<Uint8List?>> _trackArtworkRequests = {};
  List<Album> _albums = const [];
  bool _imageLoadInProgress = false;
  bool _reloadAfterImageLoad = false;
  bool _isLoadingImages = false;
  int _completedImageRequests = 0;
  int _totalImageRequests = 0;
  bool _disposed = false;

  List<Album> get albums => _albums;
  bool get isLoadingImages => _isLoadingImages;
  int get completedImageRequests => _completedImageRequests;
  int get totalImageRequests => _totalImageRequests;

  Album? albumByName(String name) {
    final key = name.trim().toLowerCase();
    for (final album in _albums) {
      if (album.name.toLowerCase() == key) return album;
    }
    return null;
  }

  void refresh() => _onTracksChanged();

  Future<Uint8List?> artworkForTrack(Track track) {
    final albumName = track.album?.trim();
    if (albumName != null && albumName.isNotEmpty) {
      final album = albumByName(albumName);
      final image = album?.image ?? _images[albumName.toLowerCase()];
      if (image != null) return Future.value(image);
      if (album != null) {
        final key = album.name.toLowerCase();
        return _albumArtworkRequests.putIfAbsent(
          key,
          () => _findAndCacheAlbumArtwork(album),
        );
      }
    }

    return _trackArtworkRequests.putIfAbsent(
      track.path,
      () => _fileService.loadEmbeddedAlbumCover(track.path),
    );
  }

  Future<bool> updateAlbum({
    required Album album,
    required String newName,
    Uint8List? image,
  }) async {
    final normalizedName = newName.trim();
    if (normalizedName.isEmpty) return false;
    final oldKey = album.name.toLowerCase();
    final newKey = normalizedName.toLowerCase();
    if (oldKey != newKey && _albums.any((item) => item.name.toLowerCase() == newKey)) {
      return false;
    }

    final previousImage = _images[oldKey] ?? album.image;
    final saved = album.name == normalizedName
        ? await _databaseService.updateAlbumInfo(
            oldName: album.name,
            newName: normalizedName,
            image: image,
          )
        : await _tracksRepository.updateAlbumName(
            oldName: album.name,
            newName: normalizedName,
            image: image,
          );
    if (!saved) return false;

    _images.remove(oldKey);
    _requestedImages.remove(oldKey);
    _albumArtworkRequests.remove(oldKey);
    final updatedImage = image ?? previousImage;
    if (updatedImage != null) _images[newKey] = updatedImage;
    _requestedImages.remove(newKey);
    _albumArtworkRequests.remove(newKey);
    _rebuildAlbums();
    notifyListeners();
    if (updatedImage == null) unawaited(_loadCachedAndFetchMissingImages());
    return true;
  }

  void _onTracksChanged() {
    if (!_tracksRepository.isInit.value || _disposed) return;
    _rebuildAlbums();
    notifyListeners();
    if (_imageLoadInProgress) {
      _reloadAfterImageLoad = true;
      return;
    }
    unawaited(_loadCachedAndFetchMissingImages());
  }

  void _rebuildAlbums() {
    final groups = <String, List<Track>>{};
    final names = <String, String>{};
    for (final track in _tracksRepository.tracks) {
      final name = track.album?.trim();
      if (name == null || name.isEmpty) continue;
      final key = name.toLowerCase();
      names.putIfAbsent(key, () => name);
      groups.putIfAbsent(key, () => []).add(track);
    }

    final keys = groups.keys.toList()
      ..sort((a, b) => names[a]!.toLowerCase().compareTo(names[b]!.toLowerCase()));
    _albums = [
      for (final key in keys)
        Album(
          name: names[key]!,
          songs: List.unmodifiable(groups[key]!),
          image: _images[key],
        ),
    ];
  }

  Future<void> _loadCachedAndFetchMissingImages() async {
    if (_imageLoadInProgress || _disposed) return;
    _imageLoadInProgress = true;
    try {
      final cached = await _databaseService.getAlbumImages();
      for (final entry in cached.entries) {
        final image = entry.value;
        if (image != null) _images[entry.key.toLowerCase()] = image;
      }
      if (_disposed) return;
      _rebuildAlbums();
      notifyListeners();

      final missing = _albums
          .where((album) => !_images.containsKey(album.name.toLowerCase()))
          .where((album) => _requestedImages.add(album.name.toLowerCase()))
          .toList();
      if (missing.isEmpty) return;

      _isLoadingImages = true;
      _completedImageRequests = 0;
      _totalImageRequests = missing.length;
      notifyListeners();
      for (var start = 0; start < missing.length; start += 3) {
        await Future.wait(missing.skip(start).take(3).map(_loadAndCacheImage));
      }
    } catch (error) {
      debugPrint('Could not load album artwork: $error');
    } finally {
      if (!_disposed) {
        _imageLoadInProgress = false;
        _isLoadingImages = false;
        notifyListeners();
        if (_reloadAfterImageLoad) {
          _reloadAfterImageLoad = false;
          unawaited(_loadCachedAndFetchMissingImages());
        }
      }
    }
  }

  Future<void> _loadAndCacheImage(Album album) async {
    try {
      await _albumArtworkRequests.putIfAbsent(
        album.name.toLowerCase(),
        () => _findAndCacheAlbumArtwork(album),
      );
    } catch (error) {
      debugPrint('Could not read artwork for ${album.name}: $error');
    } finally {
      if (!_disposed) {
        _completedImageRequests++;
        notifyListeners();
      }
    }
  }

  Future<Uint8List?> _findAndCacheAlbumArtwork(Album album) async {
    final key = album.name.toLowerCase();
    if (_images[key] != null) return _images[key];

    final cachedImage = await _databaseService.getAlbumImage(album.name);
    if (_disposed) return null;
    if (cachedImage != null) {
      _images[key] = cachedImage;
      _rebuildAlbums();
      notifyListeners();
      return cachedImage;
    }
    if (_images[key] != null) return _images[key];

    for (final track in album.songs) {
      final image = await _fileService.loadEmbeddedAlbumCover(track.path);
      if (image == null) continue;

      final albumStillExists = _albums.any((item) => item.name == album.name);
      if (!_disposed && albumStillExists && _images[key] == null) {
        await _databaseService.cacheAlbumImage(album.name, image);
        if (_images[key] == null) _images[key] = image;
        _rebuildAlbums();
        notifyListeners();
      }
      return _images[key] ?? image;
    }
    return _images[key];
  }

  @override
  void dispose() {
    _disposed = true;
    _tracksRepository.isInit.removeListener(_onTracksChanged);
    super.dispose();
  }
}
