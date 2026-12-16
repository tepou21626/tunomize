import 'package:flutter/material.dart';
import 'package:just_audio_media_kit/just_audio_media_kit.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/data/repositories/albums_repository.dart';
import 'package:tunomize/data/repositories/playback_repository.dart';
import 'package:tunomize/data/repositories/playlists_repository.dart';
import 'package:tunomize/data/repositories/artists_repository.dart';
import 'package:tunomize/data/repositories/tracks_repository.dart';
import 'package:tunomize/data/services/database_service.dart';
import 'package:tunomize/data/services/artist_image_service.dart';
import 'package:tunomize/data/services/file_service.dart';
import 'package:tunomize/data/services/music_player_service.dart';
import 'package:tunomize/data/services/storage_service.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'package:tunomize/ui/player/player_view_model.dart';
import 'package:tunomize/ui/settings/settings_view_model.dart';
import 'package:tunomize/ui/playlists/playlist_view_model.dart';

import 'ui/home/widgets/home_screen.dart';

void main() {
  JustAudioMediaKit.ensureInitialized();

  runApp(
    MultiProvider(
      providers: [
        // ------------ SERVICES ------------

        Provider(create: (context) => FileService()),
        Provider(create: (context) => MusicPlayerService()),
        Provider(create: (context) => DatabaseService()),
        Provider(create: (context) => ArtistImageService()),
        Provider(
          create: (context) =>
              StorageService(fileService: context.read<FileService>()),
        ),
        // ---------- REPOSITORIES ----------

        Provider(
          create: (context) => TracksRepository(
            fileService: context.read<FileService>(),
            databaseService: context.read<DatabaseService>(),
            storageService: context.read<StorageService>(),
          ),
        ),
        ChangeNotifierProvider(
          create: (context) => PlaylistsRepository(
            databaseService: context.read<DatabaseService>(),
            tracks: () => context.read<TracksRepository>().tracks,
          ),
        ),
        ChangeNotifierProvider(
          create: (context) => ArtistsRepository(
            tracksRepository: context.read<TracksRepository>(),
            databaseService: context.read<DatabaseService>(),
            artistImageService: context.read<ArtistImageService>(),
          ),
        ),
        ChangeNotifierProvider(
          create: (context) => AlbumsRepository(
            tracksRepository: context.read<TracksRepository>(),
            databaseService: context.read<DatabaseService>(),
            fileService: context.read<FileService>(),
          ),
        ),
        Provider(
          create: (context) {
            final tracksRepository = context.read<TracksRepository>();
            final playbackRepository = PlaybackRepository(
              fileService: context.read<FileService>(),
              musicPlayerService: context.read<MusicPlayerService>(),
              storageService: context.read<StorageService>(),
              tracksRepository: tracksRepository,
              playlistsRepository: context.read<PlaylistsRepository>(),
            );
            tracksRepository.initialized.then((_) async {
              await context.read<PlaylistsRepository>().refreshMostPlayed();
              await playbackRepository.restoreLastTrack(tracksRepository.tracks);
            });
            return playbackRepository;
          },
        ),

        // ---------- VIEW MODELS ----------

        ChangeNotifierProvider(
          create: (context) => CollectionViewModel(
            tracksRepository: context.read<TracksRepository>(),
            playbackRepository: context.read<PlaybackRepository>(),
            artistsRepository: context.read<ArtistsRepository>(),
            albumsRepository: context.read<AlbumsRepository>(),
          ),
        ),
        ChangeNotifierProvider(
          create: (context) => PlayerViewModel(
            playbackRepository: context.read<PlaybackRepository>()
          ),
        ),
        ChangeNotifierProvider(
          create: (context) => PlaylistViewModel(
            repository: context.read<PlaylistsRepository>(),
            playbackRepository: context.read<PlaybackRepository>(),
          ),
        ),
        ChangeNotifierProvider(
          create: (context) => SettingsViewModel(
            storageService: context.read<StorageService>(),
            tracksRepository: context.read<TracksRepository>(),
            playlistsRepository: context.read<PlaylistsRepository>(),
          ),
        ),
      ],
      child: HomeScreen(),
    ),
  );
}
