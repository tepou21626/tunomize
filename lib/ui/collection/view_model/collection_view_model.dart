import 'package:flutter/foundation.dart';
import 'package:tunomize/data/repositories/playback_repository.dart';
import 'package:tunomize/data/repositories/tracks_repository.dart';

import 'package:tunomize/domain/models/track.dart';

class CollectionViewModel extends ChangeNotifier {
  CollectionViewModel({
    required TracksRepository tracksRepository,
    required PlaybackRepository playbackRepository,
  }) {
    _tracksRepository = tracksRepository;
    _playbackRepository = playbackRepository;

    // Fetch tracks from music directories.
    _tracksRepository.isInit.addListener(() {
      notifyListeners();
    });
  }

  late final TracksRepository _tracksRepository;
  late final PlaybackRepository _playbackRepository;

  List<Track> get tracks => _tracksRepository.tracks;

  void selectTrack(int index) async {
    _playbackRepository.setQueue(_tracksRepository.tracks, startIndex: index);
    notifyListeners();
  }

  Future<bool> editTrack(Track oldTrack, Track newTrack) async {
    bool res = await _tracksRepository.editTrackMetadata(oldTrack, newTrack);
    if (res) {
      oldTrack.copyFrom(newTrack);
      _playbackRepository.refreshTrackMetadata(oldTrack);
    } else {
      print("Error saving changes to track!");
    }
    notifyListeners();
    return res;
  }
}
