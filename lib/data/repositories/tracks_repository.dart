import 'package:flutter/foundation.dart';
import 'package:tunomize/data/services/database_service.dart';
import 'package:tunomize/data/services/file_service.dart';
import 'package:tunomize/domain/models/album_dto.dart';
import 'package:tunomize/domain/models/artist_dto.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/domain/models/track_dto.dart';
import 'package:tunomize/domain/models/track_metadata_dto.dart';

class TracksRepository {
  /// CONSTRUCTOR.
  TracksRepository({
    required FileService fileService,
    required DatabaseService databaseService,
  }) {
    _fileService = fileService;
    _databaseService = databaseService;
    _tracks = [];
    _isInit = ValueNotifier<bool>(false);

    initializeTracks().then((_) {
      _isInit.value = true;
    });
  }

  late final FileService _fileService;
  late final DatabaseService _databaseService;

  late final List<Track> _tracks;
  late ValueNotifier<bool> _isInit;

  List<Track> get tracks => _tracks;
  ValueNotifier<bool> get isInit => _isInit;

  /// Calls [FileService] to fetch all files in given directory.
  Future<void> initializeTracks() async {
    var directories = [r"C:\Users\Tommy\Music", r"C:\Users\Tommy\Downloads"];
    var musicFiles = [];
    for (var d in directories) {
      musicFiles.addAll(await _fileService.listMp3Files(d));
    }

    List<TrackDto> trackDtoList = [];
    List<ArtistDto> artistDtoList = [];
    List<AlbumDto> albumDtoList = [];
    List<TrackMetadataDto> trackMetadataDtoList = [];
    int counter = 0;

    for (var file in musicFiles) {
      Track track = _fileService.loadTrackDataFromPath(file.path);
      TrackDto trackDto = TrackDto(id: counter, path: file.path);
      trackDtoList.add(trackDto);
      _tracks.add(track);

      ArtistDto artistDto = ArtistDto(name: track.artist);
      artistDtoList.add(artistDto);

      if (track.album != null) {
        AlbumDto albumDto = AlbumDto(name: track.album!);
        albumDtoList.add(albumDto);
      }

      TrackMetadataDto trackMetadataDto = TrackMetadataDto(
        trackId: counter++,
        title: track.title,
        artistName: track.artist,
        albumName: track.album,
        year: track.year!.year,
      );
      trackMetadataDtoList.add(trackMetadataDto);
    }

    await _databaseService.batchInsertTracks(trackDtoList);
    await _databaseService.batchInsertArtists(artistDtoList);
    await _databaseService.batchInsertAlbums(albumDtoList);
    await _databaseService.batchInsertTrackMetadata(trackMetadataDtoList);
  }

  bool editTrackTitle(Track track, String newTitle) {
    bool res = _fileService.editTrackTitle(track.path, newTitle);
    if (res) track.title = newTitle;
    return res;
  }

  Future<bool> editTrackMetadata(Track oldTrack, Track newTrack) async {
    String trackPath = oldTrack.path;
    print("Old track title: ${oldTrack.title}");
    String? trackTitle = oldTrack.title == newTrack.title
        ? null
        : newTrack.title;
    String? trackArtist = oldTrack.artist == newTrack.artist
        ? null
        : newTrack.artist;
    bool fileRes = _fileService.editTrackMetadata(
      trackPath,
      trackTitle,
      trackArtist,
    );
    bool dbRes = await _databaseService.editTrack(oldTrack, newTrack);

    return fileRes && dbRes;
  }
}
