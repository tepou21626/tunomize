import 'package:tunomize/data/services/options.dart';
import 'dart:async';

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
  final _requests = <String, Future<Uint8List?>>{};
  // Keep completed covers separate from the small queue of pending file reads.
  final _covers = <String, Uint8List?>{};
  int _coverBytes = 0;
  int get cacheBytes => _coverBytes;
  void clearCache() {
    _covers.clear();
    _coverBytes = 0;
  }

  void _forgetCover(String key) {
    _coverBytes -= _covers.remove(key)?.lengthInBytes ?? 0;
    _requests.remove(key);
  }

  void _rememberCover(String key, Uint8List? bytes) {
    const budget = 32 * 1024 * 1024;
    final size = bytes?.lengthInBytes ?? 0;
    if (size > budget) return;
    while (_covers.length >= 512 || _coverBytes + size > budget) {
      _forgetCover(_covers.keys.first);
    }
    _covers[key] = bytes;
    _coverBytes += size;
  }

  Future<void> _pending = Future.value();
  List<Album> _albums = const [];
  Map<String, Album> _albumsByName = const {};
  bool _disposed = false;

  List<Album> get albums => _albums;

  Album? albumByName(String name) => _albumsByName[name.trim().toLowerCase()];

  void refresh() => _onTracksChanged();

  Future<Uint8List?> artworkForTrack(Track track, {bool embeddedOnly = false}) {
    final name = track.album?.trim() ?? '';
    final album = embeddedOnly || name.isEmpty ? null : albumByName(name);
    final key = album == null
        ? 'file:${track.artworkRevision}:${track.path}'
        : name.toLowerCase();
    if (_covers.containsKey(key)) {
      final bytes = _covers.remove(key);
      _covers[key] = bytes;
      return SynchronousFuture<Uint8List?>(bytes);
    }
    final existing = _requests.remove(key);
    if (existing != null) return _requests[key] = existing;

    // Serialize extraction so a fling cannot spawn dozens of isolates.
    late final Future<Uint8List?> request;
    request = _pending
        .then<Uint8List?>((_) async {
          if (_disposed || _requests[key] != request) return null;
          if (album == null) {
            return _fileService.loadEmbeddedAlbumCover(track.path);
          }
          final cached =
              _images[key] ?? await _databaseService.getAlbumImage(name);
          if (cached != null) return cached;
          for (final song in album.songs) {
            if (_disposed || _requests[key] != request) return null;
            final image = await _fileService.loadEmbeddedAlbumCover(song.path);
            if (image == null) continue;
            if (!_disposed &&
                _requests[key] == request &&
                !_images.containsKey(key)) {
              await _databaseService.cacheAlbumImage(name, image);
            }
            return image;
          }
          return null;
        })
        .then<Uint8List?>((bytes) {
          if (!_disposed && _requests[key] == request) {
            _rememberCover(key, bytes);
          }
          return bytes;
        })
        .catchError((Object error) {
          debugPrint('Could not read artwork: $error');
          return null;
        })
        .whenComplete(() {
          if (_requests[key] == request) _requests.remove(key);
        });
    _pending = request.then<void>((_) {});
    if (_requests.length >= 32) _requests.remove(_requests.keys.first);
    return _requests[key] = request;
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
    if (oldKey != newKey &&
        _albums.any((item) => item.name.toLowerCase() == newKey)) {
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
    _forgetCover(oldKey);
    final updatedImage = image ?? previousImage;
    if (updatedImage != null) _images[newKey] = updatedImage;
    _forgetCover(newKey);
    _rebuildAlbums();
    notifyListeners();
    return true;
  }

  void _onTracksChanged() {
    if (!_tracksRepository.isInit.value || _disposed) return;
    _requests.clear();
    _covers.clear();
    _coverBytes = 0;
    _rebuildAlbums();
    notifyListeners();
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
      ..sort((a, b) => sortKey(names[a]!).compareTo(sortKey(names[b]!)));
    _albumsByName = {
      for (final key in keys)
        key: Album.ordered(
          name: names[key]!,
          songs: groups[key]!,
          image: _images[key],
        ),
    };
    _albums = _albumsByName.values.toList(growable: false);
  }

  @override
  void dispose() {
    _disposed = true;
    _tracksRepository.isInit.removeListener(_onTracksChanged);
    super.dispose();
  }
}
