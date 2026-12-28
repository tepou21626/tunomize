import 'package:tunomize/data/repositories/albums_repository.dart';
import 'package:tunomize/domain/models/song_clip.dart';
import 'package:tunomize/data/services/bluetooth_volume.dart';
import 'package:tunomize/data/services/equalizer.dart';
import 'package:tunomize/data/services/options.dart';
import 'package:tunomize/domain/smart_shuffle.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:tunomize/assets/constants.dart';
import 'package:tunomize/data/services/file_service.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/data/services/music_player_service.dart';
import 'package:tunomize/data/services/storage_service.dart';
import 'package:tunomize/data/repositories/tracks_repository.dart';
import 'package:tunomize/data/repositories/playlists_repository.dart';

enum SleepEnd { song, album, queue }

class PlaybackRepository {
  // Attach bounds to individual queue occurrences so reordering preserves them.
  final _clips = Expando<SongClip>();
  SongClip? get currentClip {
    final i = currentIndex.value;
    return i == null || i >= _queue.length ? null : _clips[_queue[i]];
  }

  int _remaining = 0;
  (Track, SongClip) Function()? _radio;
  final _loops = Expando<int>();
  final rewinds = <String, Map<int, int>>{};

  void continueSong() {
    if (currentClip == null) return;
    final track = _queue[currentIndex.value!];
    _radio = null;
    _clips[track] = null;
    loop.value = null;
    queueChanged.value++;
    if (!_playWhenReady) play();
  }

  Track _bounded(Track song, SongClip clip) {
    if (clip.path != song.path ||
        clip.start < 0 ||
        clip.end <= clip.start ||
        clip.end > song.duration.inMilliseconds) {
      throw ArgumentError('Invalid clip');
    }
    final item = song.clone();
    _clips[item] = clip;
    return item;
  }

  Future<void> enqueueClip(Track song, SongClip clip) =>
      enqueue(_bounded(song, clip));

  bool _repeatClip() {
    final clip = currentClip;
    if (clip == null || _remaining == 0) return false;
    if (_remaining > 0) _remaining--;
    seek(Duration(milliseconds: clip.start));
    return true;
  }

  Future<void> playClips(
    List<(Track, SongClip)> entries, {
    int plays = 1,
    (Track, SongClip) Function()? radio,
  }) {
    final songs = <Track>[];
    for (final (song, clip) in entries) {
      final item = _bounded(song, clip);
      _loops[item] = plays - 1;
      songs.add(item);
    }
    return setQueue(songs, shuffled: false, radio: radio);
  }

  final stopAfter = ValueNotifier<SleepEnd?>(null);
  final loop = ValueNotifier<(Duration, Duration?)?>(null);
  Timer? _sleep;
  final sleepUntil = ValueNotifier<DateTime?>(null);
  void setSleep({SleepEnd? end, Duration? after}) {
    _sleep?.cancel();
    stopAfter.value = end;
    sleepUntil.value = after == null ? null : DateTime.now().add(after);
    if (end != null) loop.value = null;
    if (after != null) {
      _sleep = Timer(after, () {
        sleepUntil.value = null;
        pause();
      });
    }
  }

  bool get _stopHere {
    final i = currentIndex.value;
    if (i == null || stopAfter.value == null) return false;
    if (i + 1 >= _queue.length || stopAfter.value == SleepEnd.song) return true;
    return stopAfter.value == SleepEnd.album &&
        (_queue[i].album == null || _queue[i].album != _queue[i + 1].album);
  }

  PlaybackRepository({
    required AlbumsRepository albumsRepository,
    required FileService fileService,
    required MusicPlayerService musicPlayerService,
    required StorageService storageService,
    required TracksRepository tracksRepository,
    required PlaylistsRepository playlistsRepository,
  }) {
    _fileService = fileService;
    _albumsRepository = albumsRepository;
    _musicPlayerService = musicPlayerService;
    _storageService = storageService;
    _tracksRepository = tracksRepository;
    _playlistsRepository = playlistsRepository;

    _queue = [];
    _currentIndex = ValueNotifier<int?>(null);
    _currentTrack = ValueNotifier<Track?>(null);
    _currentAlbumCover = ValueNotifier<Uint8List?>(null);
    _currentVolume = ValueNotifier<double>(1.0);

    // Listen for playback events
    _musicPlayerService.positionStream.listen((position) {
      _activeTrackPosition.value = position;
      final range = loop.value;
      if (range != null &&
          range.$2 != null &&
          position >= range.$2! &&
          !_loading &&
          _playWhenReady) {
        seek(range.$1);
        return;
      }
      final index = _currentIndex.value;
      final clip = currentClip;
      if (clip != null &&
          !_loading &&
          _playWhenReady &&
          position.inMilliseconds >= clip.end) {
        if (_stopHere) {
          setSleep();
          pause();
        } else if (_repeatClip()) {
          return;
        } else if (index! + 1 < _queue.length || repeat.value) {
          nextTrack();
        } else {
          pause();
        }
        return;
      }
      if (clip == null &&
          (index == null ||
              index + 1 >= _queue.length ||
              _clips[_queue[index + 1]] == null) &&
          crossfadeSeconds > 0 &&
          !_stopHere &&
          range == null &&
          !_loading &&
          !_fading &&
          !_fadeFailed &&
          _playWhenReady &&
          index != null &&
          _status.value == TrackStatus.PLAYING &&
          (index + 1 < _queue.length || repeat.value)) {
        final duration = _activeTrackDuration.value;
        final left = duration - position;
        final next = (index + 1) % _queue.length;
        final target = _queue[next].duration;
        final window = Duration(seconds: crossfadeSeconds);
        if (left > Duration.zero &&
            left <= window &&
            left <= duration ~/ 2 &&
            (target == Duration.zero || left <= target ~/ 2)) {
          unawaited(playAtIndex(next, overlap: left));
          return;
        }
      }
      if (position.inSeconds - _lastSavedPositionSeconds >= 5) {
        _lastSavedPositionSeconds = position.inSeconds;
        savePlaybackState();
      }
    });

    _musicPlayerService.durationStream.listen((duration) {
      if (duration != null) _activeTrackDuration.value = duration;
    });

    _musicPlayerService.playerStateStream.listen((state) {
      final completed = state.processingState == ProcessingState.completed;
      _status.value = state.playing && !completed
          ? TrackStatus.PLAYING
          : TrackStatus.PAUSED;
      final justFinished = completed && !_completed;
      _completed = completed;
      if (!justFinished || !state.playing || _loading) return;
      final selection = _selection;
      scheduleMicrotask(() {
        if (selection != _selection || !_completed || !_playWhenReady) return;
        if (_stopHere) {
          setSleep();
          pause();
          return;
        }
        if (loop.value?.$2 != null) {
          seek(loop.value!.$1);
          return;
        }
        if (_repeatClip()) return;
        final index = _currentIndex.value;
        if (index != null && (index + 1 < _queue.length || repeat.value)) {
          nextTrack();
        } else {
          pause();
        }
      });
    });
  }

  BluetoothVolume? protection;
  Future<void> enableBluetoothProtection() async {
    final guard = protection = BluetoothVolume(
      volume: _currentVolume,
      apply: _musicPlayerService.setVolume,
      pause: pause,
      isPlaying: () => _status.value == TrackStatus.PLAYING,
    );
    guard.active.addListener(() {
      final output = guard.active.value;
      unawaited(
        equalizer.output(output?.bluetooth == true ? output?.address : null),
      );
    });
    await guard.load();
  }

  int crossfadeSeconds = 0;
  bool _completed = false;
  bool _loading = false;
  int _selection = 0;
  bool _playWhenReady = false;

  /// Restores the last selected track once the library is ready. The track is
  /// loaded into the audio player but playback remains paused.
  Future<void> restoreLastTrack(List<Track> libraryTracks) async {
    if (_selection != 0 || _currentTrack.value != null) return;
    if (!Option.resume.enabled) return;
    final savedState = await _storageService.loadPlaybackState();
    if (_selection != 0) return;
    if (savedState != null) {
      final paths =
          (savedState['queuePaths'] as List?)?.whereType<String>().toList() ??
          [];
      shuffleMode.value = ShuffleMode.values.firstWhere(
        (mode) => mode.name == savedState['shuffleMode'],
        orElse: () => ShuffleMode.random,
      );
      _recent.addAll(
        (savedState['recentPlays'] as List?)?.whereType<String>().take(50) ??
            const <String>[],
      );
      repeat.value = savedState['repeat'] == true;
      final order = (savedState['sourceOrder'] as List?)
          ?.whereType<int>()
          .toList();
      if (order != null && order.length == paths.length) {
        _sourceOrder = [];
        shuffle.value = true;
      }
      if (paths.isEmpty) return;
      final saved = (savedState['currentIndex'] as num?)?.toInt() ?? 0;
      var target = 0;
      final tracksByPath = {
        for (final track in libraryTracks) track.path: track,
      };
      final restoredQueue = <Track>[];
      for (final (i, path) in paths.indexed) {
        if (i <= saved) target = restoredQueue.length;
        final track = tracksByPath[path];
        if (track != null) {
          restoredQueue.add(track);
        } else {
          try {
            restoredQueue.add(_fileService.loadTrackDataFromPath(path));
          } catch (error) {
            debugPrint('Could not restore queued track $path: $error');
            continue;
          }
        }
        if (_sourceOrder != null) {
          _sourceOrder!.add(order![i]);
        }
      }
      if (restoredQueue.isNotEmpty) {
        _queue
          ..clear()
          ..addAll(restoredQueue);
        final index = target.clamp(0, restoredQueue.length - 1);
        queueChanged.value++;
        _currentIndex.value = index;

        final savedVolume = (savedState['volume'] as num?)?.toDouble();
        if (savedVolume != null) {
          final volume = savedVolume
              .clamp(0.0, _currentVolume.value)
              .toDouble();
          if (protection != null) {
            await protection!.restore(savedVolume.clamp(0.0, 1.0));
          } else {
            await _musicPlayerService.setVolume(volume);
          }
          if (_selection != 0) return;
          if (protection == null && volume < _currentVolume.value) {
            _currentVolume.value = volume;
          }
        }
        try {
          final duration = await _musicPlayerService.selectTrack(
            restoredQueue[index],
          );
          if (_selection != 0) return;
          _activeTrackDuration.value =
              duration ?? restoredQueue[index].duration;
          final milliseconds =
              (savedState['positionMilliseconds'] as num?)?.toInt() ?? 0;
          final position =
              saved >= 0 &&
                  saved < paths.length &&
                  paths[saved] == restoredQueue[index].path &&
                  milliseconds > 0 &&
                  milliseconds < _activeTrackDuration.value.inMilliseconds
              ? milliseconds
              : 0;
          await _musicPlayerService.adjustPosition(
            Duration(milliseconds: position),
          );
          if (_selection != 0) return;
          _currentTrack.value = restoredQueue[index];
          unawaited(_loadCover(restoredQueue[index]));
          _activeTrackPosition.value = Duration(milliseconds: position);
          _lastSavedPositionSeconds = position ~/ 1000;
          return;
        } catch (error, stackTrace) {
          debugPrint('Could not restore playback state: $error\n$stackTrace');
        }
      }
    }

    if (_selection != 0 || savedState != null) return;
    final savedTrack = await _storageService.loadSelectedTrack();
    if (_selection != 0 || savedTrack == null) return;

    final libraryIndex = libraryTracks.indexWhere(
      (track) => track.path == savedTrack.path,
    );
    if (libraryIndex >= 0) {
      _queue
        ..clear()
        ..addAll(libraryTracks);
      _currentIndex.value = libraryIndex;
    } else {
      _queue
        ..clear()
        ..add(savedTrack);
      _currentIndex.value = 0;
    }

    queueChanged.value++;
    final track = libraryIndex >= 0 ? libraryTracks[libraryIndex] : savedTrack;
    try {
      final duration = await _musicPlayerService.selectTrack(track);
      if (_selection != 0) return;
      _currentTrack.value = track;
      unawaited(_loadCover(track));
      _activeTrackDuration.value = duration ?? track.duration;
    } catch (error, stackTrace) {
      debugPrint('Could not restore ${savedTrack.path}: $error\n$stackTrace');
    }
  }

  // Queue and playback state
  List<Track> get queue => List.unmodifiable(_queue);
  ValueNotifier<int?> get currentIndex => _currentIndex;
  ValueNotifier<Track?> get currentTrack => _currentTrack;
  ValueNotifier<TrackStatus> get status => _status;
  ValueNotifier<Duration> get activeTrackPosition => _activeTrackPosition;
  ValueNotifier<Duration> get activeTrackDuration => _activeTrackDuration;
  int _coverRequest = 0;
  Future<void> _loadCover(Track track) async {
    final request = ++_coverRequest;
    _currentAlbumCover.value = null;
    Uint8List? bytes = track.artworkRevision > 0
        ? await _tracksRepository.artwork(track.path)
        : null;
    if (bytes == null || bytes.isEmpty) {
      bytes = await _fileService.loadEmbeddedAlbumCover(track.path);
    }
    if ((bytes == null || bytes.isEmpty) &&
        request == _coverRequest &&
        _albumsRepository.albumByName(track.album?.trim() ?? '') != null) {
      bytes = await _albumsRepository.artworkForTrack(track);
    }
    if (request == _coverRequest && _currentTrack.value?.path == track.path) {
      _currentAlbumCover.value = bytes;
    }
  }

  ValueNotifier<Uint8List?> get currentAlbumCover => _currentAlbumCover;
  ValueNotifier<double> get currentVolume => _currentVolume;

  late final FileService _fileService;
  late final AlbumsRepository _albumsRepository;
  late final MusicPlayerService _musicPlayerService;
  late final StorageService _storageService;
  late final TracksRepository _tracksRepository;
  late final PlaylistsRepository _playlistsRepository;

  late final List<Track> _queue;
  late final ValueNotifier<int?> _currentIndex;
  late final ValueNotifier<Track?> _currentTrack;
  late final ValueNotifier<Uint8List?> _currentAlbumCover;
  late final ValueNotifier<double> _currentVolume;
  int _lastSavedPositionSeconds = -5;

  Future<void> clearRecent() async {
    _recent.clear();
    await savePlaybackState();
  }

  int? _lastSavedSelection;

  Future<void> savePlaybackState() async {
    // Path-only snapshots would restore excerpts as entire songs.
    if (_queue.any((item) => _clips[item] != null)) return;
    if (!Option.resume.enabled || Option.private.enabled) return;
    final track = _currentTrack.value;
    if (track == null && _selection == 0) return;
    _lastSavedSelection = _selection;
    if (track != null) _storageService.saveSelectedTrack(track);
    await _storageService.savePlaybackState(
      queuePaths: _queue.map((track) => track.path).toList(),
      currentIndex: _currentIndex.value ?? 0,
      repeat: repeat.value,
      sourceOrder: _sourceOrder,
      shuffleMode: shuffleMode.value.name,
      recentPlays: _recent.toList(),
      positionMilliseconds: _activeTrackPosition.value.inMilliseconds,
      volume: protection?.savedVolume ?? _currentVolume.value,
    );
  }

  final ValueNotifier<TrackStatus> _status = ValueNotifier(TrackStatus.PAUSED);
  final ValueNotifier<Duration> _activeTrackPosition = ValueNotifier(
    Duration.zero,
  );
  final ValueNotifier<Duration> _activeTrackDuration = ValueNotifier(
    Duration.zero,
  );

  Future<void> setQueue(
    List<Track> tracks, {
    int startIndex = 0,
    bool? shuffled,
    (Track, SongClip) Function()? radio,
  }) async {
    _radio = radio;
    if (startIndex < 0 || startIndex >= tracks.length) return;
    final useShuffle = shuffled ?? shuffle.value;
    // Selecting another row in the same list needn't republish every
    // MediaItem to Android. Keep explicit and implicit reshuffles intact.
    if (!useShuffle && !shuffle.value && listEquals(_queue, tracks)) {
      return playAtIndex(startIndex);
    }
    _queue.clear();
    _queue.addAll(tracks);
    _sourceOrder = null;
    if (useShuffle) {
      startIndex = _shuffleFrom(shuffled == true ? null : startIndex);
    }
    shuffle.value = useShuffle;
    queueChanged.value++;
    await playAtIndex(startIndex);
  }

  final queueChanged = ValueNotifier(0);
  Future<void> acceptQueue(
    List<Track> tracks,
    int index,
    Duration position,
  ) async {
    if (index < 0 || index >= tracks.length) return;
    pause();
    setSleep();
    _radio = null;
    _queue
      ..clear()
      ..addAll(tracks);
    _sourceOrder = null;
    shuffle.value = false;
    queueChanged.value++;
    final expected = _selection + 1;
    await playAtIndex(index, autoplay: false);
    if (_selection == expected &&
        position > Duration.zero &&
        position < _activeTrackDuration.value) {
      seek(position);
    }
  }

  final repeat = ValueNotifier(false);
  final shuffle = ValueNotifier(false);
  // Original slot per queued occurrence, including duplicate tracks.
  List<int>? _sourceOrder;

  final shuffleMode = ValueNotifier(ShuffleMode.random);
  final _recent = <String>{};
  Iterable<String> get recentlyPlayed => _recent.toList().reversed;

  void selectShuffleMode(ShuffleMode mode) {
    final current = currentIndex.value;
    if (current == null) return;
    _cancelFade();
    shuffleMode.value = mode;
    currentIndex.value = _shuffleFrom(current);
    shuffle.value = true;
    queueChanged.value++;
    savePlaybackState();
  }

  int _shuffleFrom(int? current) {
    final slots = shuffleSlots(
      _queue,
      shuffleMode.value,
      current: current,
      isLiked: _playlistsRepository.isLiked,
      recent: _recent.toList(),
    );
    final original = _sourceOrder;
    _queue.setAll(0, [for (final slot in slots) _queue[slot]]);
    _sourceOrder = original == null
        ? slots
        : [for (final slot in slots) original[slot]];
    return 0;
  }

  void toggleShuffle() {
    final current = currentIndex.value;
    if (current == null) return;
    _cancelFade();
    final order = _sourceOrder;
    if (order == null) {
      currentIndex.value = _shuffleFrom(current);
    } else {
      final slots = List.generate(order.length, (i) => i)
        ..sort((a, b) => order[a].compareTo(order[b]));
      _queue.setAll(0, [for (final slot in slots) _queue[slot]]);
      _sourceOrder = null;
      currentIndex.value = slots.indexOf(current);
    }
    shuffle.value = _sourceOrder != null;
    queueChanged.value++;
    savePlaybackState();
  }

  void toggleRepeat() {
    if (currentIndex.value == _queue.length - 1) _cancelFade();
    repeat.value = !repeat.value;
    savePlaybackState();
  }

  Future<void> enqueue(Track track) async {
    if (_fading && currentIndex.value == _queue.length - 1) _cancelFade();
    _queue.add(track);
    final order = _sourceOrder;
    if (order != null) {
      final last = order.fold<int>(-1, (a, b) => a > b ? a : b);
      order.add(last + 1);
    }
    queueChanged.value++;
    if (_queue.length == 1) {
      await playAtIndex(0, autoplay: false);
    } else {
      await savePlaybackState();
    }
  }

  void moveTrack(int from, int to) {
    final current = currentIndex.value;
    if (current == null || from == to) return;
    _cancelFade();
    _queue.insert(to, _queue.removeAt(from));
    final order = _sourceOrder;
    if (order != null) order.insert(to, order.removeAt(from));
    if (current == from) {
      currentIndex.value = to;
    } else if (from < current && to >= current) {
      currentIndex.value = current - 1;
    } else if (from > current && to <= current) {
      currentIndex.value = current + 1;
    }
    queueChanged.value++;
    savePlaybackState();
  }

  void Function() removeWithUndo(int index) {
    final track = _queue[index];
    final slot = _sourceOrder?[index];
    removeTrack(index);
    final revision = queueChanged.value;
    return () {
      if (queueChanged.value != revision) return;
      if (_queue.isEmpty) {
        enqueue(track);
        return;
      }
      _cancelFade();
      _queue.insert(index, track);
      if (slot != null) _sourceOrder!.insert(index, slot);
      final current = currentIndex.value;
      if (current != null && index <= current) currentIndex.value = current + 1;
      queueChanged.value++;
      savePlaybackState();
    };
  }

  void removeTrack(int index) {
    final current = currentIndex.value;
    if (current == null) return;
    _cancelFade();
    _queue.removeAt(index);
    _sourceOrder?.removeAt(index);
    if (_queue.isEmpty) {
      ++_selection;
      _loading = _playWhenReady = false;
      unawaited(_musicPlayerService.pause());
      currentIndex.value = null;
      currentTrack.value = null;
      _currentAlbumCover.value = null;
      _activeTrackDuration.value = _activeTrackPosition.value = Duration.zero;
    } else if (index == current) {
      playAtIndex(index.clamp(0, _queue.length - 1), autoplay: _playWhenReady);
    } else if (index < current) {
      currentIndex.value = current - 1;
    }
    queueChanged.value++;
    savePlaybackState();
  }

  bool _fading = false;
  bool _fadeFailed = false;

  void _cancelFade() {
    if (!_fading) return;
    _fading = false;
    ++_selection;
    _musicPlayerService.cancelBlend();
  }

  Future<void> _beginFade(int index, Duration overlap) async {
    final selection = ++_selection;
    _fading = true;
    final track = _queue[index];
    try {
      await _musicPlayerService.blend(
        track,
        overlap,
        onHandoff: (position, duration) {
          if (selection != _selection || !_fading) return;
          _fading = false;
          _showTrack(index, position, duration ?? track.duration);
          _rememberPlay(track);
          unawaited(_recordPlay(track, selection));
        },
      );
      if (selection != _selection || !_fading) return;
      await _musicPlayerService.play();
    } catch (error) {
      if (selection != _selection || !_fading) return;
      _cancelFade();
      _fadeFailed = true;
      debugPrint('Could not crossfade: $error');
      // Otherwise let the normal completion listener advance the queue.
      if (_playWhenReady &&
          _activeTrackPosition.value >= _activeTrackDuration.value) {
        await playAtIndex(index);
      }
    }
  }

  void _showTrack(int index, Duration position, Duration duration) {
    loop.value = null;
    _fadeFailed = false;
    _lastSavedPositionSeconds = position.inSeconds;
    _currentIndex.value = index;
    _activeTrackPosition.value = position;
    _activeTrackDuration.value = duration;
    _currentTrack.value = _queue[index];
    unawaited(_loadCover(_queue[index]));
  }

  void _rememberPlay(Track track) {
    if (Option.private.enabled) return;
    _recent
      ..remove(track.path)
      ..add(track.path);
    if (_recent.length > 50) _recent.remove(_recent.first);
    unawaited(savePlaybackState());
  }

  Future<void> _recordPlay(Track track, int selection) async {
    try {
      if (Option.private.enabled) return;
      await _tracksRepository.recordTrackPlayed(track);
      if (selection == _selection) _currentTrack.value = track.clone();
      await _playlistsRepository.refreshMostPlayed();
    } catch (error, stackTrace) {
      debugPrint(
        'Could not update play count for ${track.path}: $error\n$stackTrace',
      );
    }
  }

  Future<void> playAtIndex(
    int index, {
    bool autoplay = true,
    Duration? overlap,
  }) async {
    if (index < 0 || index >= _queue.length) return;
    // Position listeners can request the same overlap on consecutive ticks.
    if (autoplay && overlap != null && overlap > Duration.zero) {
      if (_loading || _fading || _fadeFailed || !_playWhenReady) return;
      return _beginFade(index, overlap);
    }
    _cancelFade();
    final selection = ++_selection;
    _loading = true;
    _playWhenReady = autoplay;
    final track = _queue[index];
    _remaining = _loops[track] ?? 0;
    if (_radio != null && index == _queue.length - 1) {
      final (song, clip) = _radio!();
      unawaited(enqueueClip(song, clip));
    }
    _showTrack(index, Duration.zero, Duration.zero);
    try {
      final clip = _clips[track];
      if (clip != null) {
        // A running player can start the new file before the initial seek.
        await _musicPlayerService.pause();
        if (selection != _selection) return;
      }
      final duration = await _musicPlayerService.selectTrack(track);
      if (selection != _selection) return;
      if (clip != null) {
        // The duration stream may not emit when switching ranges in one file.
        if (_activeTrackDuration.value == Duration.zero) {
          _activeTrackDuration.value =
              duration != null && duration > Duration.zero
              ? duration
              : track.duration;
        }
        final start = Duration(milliseconds: clip.start);
        await _musicPlayerService.adjustPosition(start);
        if (selection != _selection) return;
        _activeTrackPosition.value = start;
      }
      _loading = false;
      if (!_playWhenReady) return;
      await _startPlayback(selection, record: true);
    } catch (error, stackTrace) {
      if (selection != _selection) return;
      _loading = false;
      debugPrint('Could not play ${track.path}: $error\n$stackTrace');
    } finally {
      // Successful starts save the selection together with recent plays.
      // Persist paused or failed selections too, unless already superseded.
      if (selection == _selection && _lastSavedSelection != selection) {
        unawaited(savePlaybackState());
      }
    }
  }

  Future<bool> deleteFile(Track track) async {
    if (!await _tracksRepository.deleteFile(track.path)) return false;
    for (int i = _queue.length - 1; i >= 0; i--) {
      if (_queue[i].path == track.path) removeTrack(i);
    }
    await _playlistsRepository.initialize();
    await _playlistsRepository.refreshMostPlayed();
    return true;
  }

  void refreshTrackMetadata(Track track) {
    for (final item in _queue.where((t) => t.path == track.path)) {
      item.copyFrom(track);
    }
    if (_currentTrack.value?.path == track.path) {
      _currentTrack.value = track.clone();
      unawaited(_loadCover(track));
    }
  }

  void nextTrack() {
    if (_currentIndex.value == null) return;
    final nextIndex = _currentIndex.value! + 1;
    if (nextIndex < _queue.length) {
      playAtIndex(nextIndex);
    } else if (repeat.value) {
      playAtIndex(0);
    }
  }

  void previousTrack() {
    if (_currentIndex.value == null) return;

    if (_activeTrackPosition.value.inSeconds <
        PlaybackConstants.REQUIRED_SECONDS_TO_GO_TO_PREVIOUS) {
      final prevIndex = _currentIndex.value! - 1;
      if (prevIndex >= 0) {
        playAtIndex(prevIndex);
      } else if (repeat.value) {
        playAtIndex(_queue.length - 1);
      }
    } else {
      seek(Duration(seconds: 0));
    }
  }

  void play() {
    if (currentTrack.value == null) return;
    _playWhenReady = true;
    if (!_loading) unawaited(_startPlayback(_selection));
  }

  Future<void> _startPlayback(int selection, {bool record = false}) async {
    try {
      final clip = currentClip;
      if ((clip != null &&
              _activeTrackPosition.value.inMilliseconds >= clip.end) ||
          _completed ||
          (_activeTrackDuration.value > Duration.zero &&
              _activeTrackPosition.value >= _activeTrackDuration.value)) {
        await _musicPlayerService.adjustPosition(
          Duration(milliseconds: clip?.start ?? 0),
        );
      }
      if (selection != _selection || !_playWhenReady) return;
      final guard = protection;
      if (guard != null) {
        if (!await guard.prepare() ||
            selection != _selection ||
            !_playWhenReady) {
          return;
        }
        guard.startFade();
      }
      final song = _queue[currentIndex.value!];
      // just_audio's play future can stay pending until playback stops.
      unawaited(
        _musicPlayerService.play().catchError((Object error) {
          if (selection == _selection) {
            debugPrint('Could not start playback: $error');
            pause();
          }
        }),
      );
      _rememberPlay(song);
      if (record) await _recordPlay(song, selection);
    } catch (error) {
      if (selection == _selection) {
        debugPrint('Could not start playback: $error');
        pause();
      }
    }
  }

  void pause() {
    _cancelFade();
    _playWhenReady = false;
    unawaited(_musicPlayerService.pause());
    savePlaybackState();
  }

  void seek(Duration position) {
    _cancelFade();
    final clip = currentClip;
    if (clip != null) {
      position = Duration(
        milliseconds: position.inMilliseconds.clamp(clip.start, clip.end),
      );
    }
    final path = currentTrack.value?.path;
    if (path != null &&
        clip == null &&
        loop.value == null &&
        (_activeTrackPosition.value - position).inSeconds >= 3) {
      final counts = rewinds.putIfAbsent(path, () => {});
      counts.update(position.inSeconds ~/ 5, (n) => n + 1, ifAbsent: () => 1);
    }
    _musicPlayerService.adjustPosition(position);
    _activeTrackPosition.value = position;
    _lastSavedPositionSeconds = position.inSeconds;
    savePlaybackState();
  }

  void setVolume(double targetVolume) {
    final value = targetVolume.clamp(0.0, 1.0);
    if (protection != null) {
      protection!.adjust(value);
    } else {
      _musicPlayerService.setVolume(value);
      _currentVolume.value = value;
    }
    savePlaybackState();
  }
}
