import 'package:shared_preferences/shared_preferences.dart';
import 'package:tunomize/assets/constants.dart';
import 'package:tunomize/data/services/file_service.dart';
import 'package:tunomize/domain/models/track.dart';

class StorageService {
  StorageService({required FileService fileService})
    : _fileService = fileService;

  final FileService _fileService;
  final _storage = SharedPreferencesAsync();

  void saveSelectedTrack(Track track) {
    _storage.setString(StorageConstants.SELECTED_TRACK_PATH, track.path);
  }

  Future<Track?> loadSelectedTrack() async {
    String? trackPath = await _storage.getString(StorageConstants.SELECTED_TRACK_PATH);

    if (trackPath == null) return null;

    return _fileService.loadTrackDataFromPath(trackPath);
  }
}
