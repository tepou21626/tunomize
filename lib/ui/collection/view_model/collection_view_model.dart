import 'package:tunomize/data/services/options.dart';
import 'package:tunomize/ui/core/track_sort.dart';
import 'package:flutter/foundation.dart';
import 'package:tunomize/data/services/batch_tags.dart';
import 'package:tunomize/data/repositories/albums_repository.dart';
import 'package:tunomize/data/repositories/artists_repository.dart';
import 'package:tunomize/data/repositories/playback_repository.dart';
import 'package:tunomize/data/repositories/tracks_repository.dart';
import 'package:tunomize/domain/models/artist.dart';
import 'package:tunomize/domain/models/album.dart';
import 'package:tunomize/domain/models/track.dart';

class CollectionViewModel extends ChangeNotifier {
  CollectionViewModel({
    required TracksRepository tracksRepository,
    required PlaybackRepository playbackRepository,
    required ArtistsRepository artistsRepository,
    required AlbumsRepository albumsRepository,
  }) {
    _tracksRepository = tracksRepository;
    _playbackRepository = playbackRepository;
    _artistsRepository = artistsRepository;
    _albumsRepository = albumsRepository;
    _artistsRepository.addListener(_onArtistsChanged);
    _albumsRepository.addListener(_onAlbumsChanged);

    // Fetch tracks from music directories.
    _tracksListener = () {
      _sorted = null;
      notifyListeners();
    };
    _tracksRepository.isInit.addListener(_tracksListener);
    _playCountListener = () => notifyListeners();
    _tracksRepository.playCountRevision.addListener(_playCountListener);
  }

  late final TracksRepository _tracksRepository;
  late final PlaybackRepository _playbackRepository;
  late final ArtistsRepository _artistsRepository;
  late final AlbumsRepository _albumsRepository;
  late final VoidCallback _tracksListener;
  late final VoidCallback _playCountListener;
  String? _selectedArtistName;
  String? _selectedAlbumName;

  List<Track>? _sorted;
  bool? _sortedIgnoringArticles;
  List<Track> get tracks {
    final ignoreArticles = Option.articles.enabled;
    if (_sortedIgnoringArticles != ignoreArticles) {
      _sorted = null;
      _sortedIgnoringArticles = ignoreArticles;
    }
    return _sorted ??= sortedSongs(_tracksRepository.tracks);
  }

  bool get isInitialized => _tracksRepository.isInit.value;

  List<Artist> get artists => _artistsRepository.artists;
  List<Album> get albums => _albumsRepository.albums;
  Artist? get selectedArtist => _selectedArtistName == null
      ? null
      : _artistsRepository.artistByName(_selectedArtistName!);
  Album? get selectedAlbum => _selectedAlbumName == null
      ? null
      : _albumsRepository.albumByName(_selectedAlbumName!);
  List<String> get artistNames =>
      _artistsRepository.artists.map((artist) => artist.name).toList();
  List<String> get albumNames =>
      _albumsRepository.albums.map((album) => album.name).toList();

  Artist? artistByName(String name) => _artistsRepository.artistByName(name);
  Album? albumByName(String name) => _albumsRepository.albumByName(name);

  Future<Uint8List?> loadEditorArtwork(Track track) async {
    if (track.artworkRevision > 0) {
      final saved = await _tracksRepository.artwork(track.path);
      if (saved != null) return saved;
    }
    final embedded = await _tracksRepository.embeddedArtwork(track.path);
    if (embedded != null) return embedded;
    return loadTrackArtwork(track);
  }

  Future<Uint8List?> loadTrackArtwork(Track track) => track.artworkRevision > 0
      ? _tracksRepository.artwork(track.path)
      : _albumsRepository.artworkForTrack(track);

  Future<Uint8List?> loadThumbnailFallback(Track track) =>
      _albumsRepository.artworkForTrack(track, embeddedOnly: true);

  Future<bool> writeFrontCover(Track track, Uint8List bytes) =>
      _tracksRepository.writeFrontCover(track.path, bytes);

  Future<void> saveArtwork(Track track, Uint8List bytes) async {
    await _tracksRepository.saveArtwork(track, bytes);
    _playbackRepository.refreshTrackMetadata(track);
  }

  Future<bool> deleteFile(Track track) => _playbackRepository.deleteFile(track);

  Future<int> deleteTag(String name) => _tracksRepository.deleteTag(name);
  Future<bool> editTags(Track song, List<String> tags) async {
    final saved = await _tracksRepository.editTags(song, tags);
    _playbackRepository.refreshTrackMetadata(song);
    notifyListeners();
    return saved;
  }

  Future<List<String>> deleteGenre(String name) async {
    final failures = await _tracksRepository.deleteGenre(name);
    final current = _playbackRepository.currentTrack.value;
    if (current != null) {
      final updated = tracks
          .where((track) => track.path == current.path)
          .firstOrNull;
      if (updated != null) _playbackRepository.refreshTrackMetadata(updated);
    }
    return failures.values.toList();
  }

  Future<bool> editArtist({
    required Artist artist,
    required String newName,
    Uint8List? image,
  }) async {
    final saved = await _artistsRepository.updateArtist(
      artist: artist,
      newName: newName,
      image: image,
    );
    if (saved) {
      if (_selectedArtistName?.toLowerCase() == artist.name.toLowerCase()) {
        _selectedArtistName = newName.trim();
      }
      final currentTrack = _playbackRepository.currentTrack.value;
      if (currentTrack != null) {
        _playbackRepository.refreshTrackMetadata(currentTrack);
      }
      notifyListeners();
    }
    return saved;
  }

  Future<bool> editAlbum({
    required Album album,
    required String newName,
    Uint8List? image,
  }) async {
    final saved = await _albumsRepository.updateAlbum(
      album: album,
      newName: newName,
      image: image,
    );
    if (saved) {
      if (_selectedAlbumName?.toLowerCase() == album.name.toLowerCase()) {
        _selectedAlbumName = newName.trim();
      }
      final currentTrack = _playbackRepository.currentTrack.value;
      if (currentTrack != null) {
        _playbackRepository.refreshTrackMetadata(currentTrack);
      }
      notifyListeners();
    }
    return saved;
  }

  void openArtist(String artistName) {
    _selectedArtistName = artistName;
    notifyListeners();
  }

  void closeArtist() {
    _selectedArtistName = null;
    notifyListeners();
  }

  void openAlbum(String albumName) {
    _selectedAlbumName = albumName;
    notifyListeners();
  }

  void closeAlbum() {
    _selectedAlbumName = null;
    notifyListeners();
  }

  void _onArtistsChanged() => notifyListeners();
  void _onAlbumsChanged() {
    _previewKeys[this] = null;
    notifyListeners();
  }

  Future<void> playCollection(
    List<Track> songs, {
    required bool shuffled,
  }) async {
    await _playbackRepository.setQueue(songs, shuffled: shuffled);
    notifyListeners();
  }

  Future<void> selectTrack(int index, {List<Track>? source}) async {
    await _playbackRepository.setQueue(source ?? tracks, startIndex: index);
    notifyListeners();
  }

  Future<Map<String, String>> batchEdit(
    List<Track> songs,
    TagChanges changes,
    ValueChanged<int> progress,
  ) async {
    final failed = await _tracksRepository.batchEdit(songs, changes, progress);
    final updated = {
      for (final song in songs)
        if (!failed.containsKey(song.path)) song.path: song,
    };
    for (final queued in _playbackRepository.queue) {
      final match = updated[queued.path];
      if (match != null && !identical(match, queued)) queued.copyFrom(match);
    }
    final current = updated[_playbackRepository.currentTrack.value?.path];
    if (current != null) _playbackRepository.refreshTrackMetadata(current);
    return failed;
  }

  Future<bool> editTrack(
    Track oldTrack,
    Track newTrack, {
    Uint8List? artwork,
  }) async {
    bool res = await _tracksRepository.editTrackMetadata(
      oldTrack,
      newTrack,
      artwork: artwork,
    );
    if (res) {
      oldTrack.copyFrom(newTrack);
      _sorted = null;
      _playbackRepository.refreshTrackMetadata(oldTrack);
      _artistsRepository.refresh();
      _albumsRepository.refresh();
    } else {
      debugPrint("Error saving changes to track!");
    }
    notifyListeners();
    return res;
  }

  @override
  void dispose() {
    _tracksRepository.isInit.removeListener(_tracksListener);
    _tracksRepository.playCountRevision.removeListener(_playCountListener);
    _artistsRepository.removeListener(_onArtistsChanged);
    _albumsRepository.removeListener(_onAlbumsChanged);
    super.dispose();
  }
}

// Flutter's decoded ResizeImage cache uses MemoryImage byte identity. Keep
// those keys reachable by song without retaining large source files ourselves.
typedef _PreviewKey = (String?, String?, int);
final _previewKeys = Expando<Map<_PreviewKey, WeakReference<Uint8List>>>();

extension SongPreviews on CollectionViewModel {
  _PreviewKey _previewKey(Track track) {
    final album = track.album?.trim().toLowerCase();
    final shared =
        track.artworkRevision == 0 && album != null && album.isNotEmpty;
    return (shared ? null : track.path, album, track.artworkRevision);
  }

  Uint8List? cachedPreview(Track track) {
    final keys = _previewKeys[this];
    if (keys == null) return null;
    final key = _previewKey(track);
    final entry = keys.remove(key);
    final bytes = entry?.target;
    if (entry != null && bytes != null) keys[key] = entry;
    return bytes;
  }

  void rememberPreview(Track track, Uint8List bytes) {
    final keys = _previewKeys[this] ??= {};
    final key = _previewKey(track);
    keys.remove(key);
    if (keys.length >= 1024) keys.remove(keys.keys.first);
    keys[key] = WeakReference(bytes);
  }
}

List<Track> sortedSongs(List<Track> songs) =>
    sortedPlaylist(songs, PlaylistSort.title);
