import 'ui/library_tools/backup_screen.dart';
import 'package:tunomize/data/services/options.dart';
import 'dart:io';
import 'package:tunomize/data/services/equalizer.dart';
import 'package:tunomize/data/services/listening_log.dart';

import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:just_audio_media_kit/just_audio_media_kit.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/data/repositories/albums_repository.dart';
import 'package:tunomize/data/repositories/playback_repository.dart';
import 'package:tunomize/data/repositories/playlists_repository.dart';
import 'package:tunomize/data/repositories/artists_repository.dart';
import 'package:tunomize/data/repositories/tracks_repository.dart';
import 'package:tunomize/data/services/database_service.dart';
import 'package:tunomize/ui/library_tools/device_transfer_screen.dart';
import 'package:tunomize/data/services/file_service.dart';
import 'package:tunomize/data/services/music_player_service.dart';
import 'package:tunomize/data/services/playback_handler.dart';
import 'package:tunomize/data/services/storage_service.dart';
import 'package:tunomize/data/services/studio_preview.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'package:tunomize/ui/player/player_view_model.dart';
import 'package:tunomize/ui/settings/settings_view_model.dart';
import 'package:tunomize/ui/playlists/playlist_view_model.dart';

import 'ui/home/widgets/home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await options.load();
  JustAudioMediaKit.ensureInitialized();
  await equalizer.restore();

  final handler = Platform.isAndroid
      ? await AudioService.init(
          builder: PlaybackHandler.new,
          config: const AudioServiceConfig(
            androidNotificationChannelId: 'com.example.tunomize.playback',
            androidNotificationChannelName: 'Music playback',
            androidNotificationIcon: 'drawable/ic_stat_tunomize',
            androidStopForegroundOnPause: false,
          ),
        )
      : null;

  runApp(
    MultiProvider(
      providers: [
        // ------------ SERVICES ------------

        Provider(
          create: (_) => TransferSessions(),
          dispose: (_, sessions) => sessions.dispose(),
        ),
        Provider(create: (context) => FileService()),
        Provider(create: (context) => MusicPlayerService()),
        Provider(create: (context) => DatabaseService()),
        Provider(
          lazy: false,
          create: (context) => ListeningLog(
            context.read<DatabaseService>(),
            context.read<MusicPlayerService>().playerStateStream,
          ),
          dispose: (_, log) => log.dispose(),
        ),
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
            addedTimes: context.read<TracksRepository>().addedTimes,
          ),
        ),
        ChangeNotifierProvider(
          create: (context) => ArtistsRepository(
            tracksRepository: context.read<TracksRepository>(),
            databaseService: context.read<DatabaseService>(),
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
          lazy: false,
          create: (context) {
            final tracksRepository = context.read<TracksRepository>();
            final playlistsRepository = context.read<PlaylistsRepository>();
            final playbackRepository = PlaybackRepository(
              albumsRepository: context.read<AlbumsRepository>(),
              fileService: context.read<FileService>(),
              musicPlayerService: context.read<MusicPlayerService>(),
              storageService: context.read<StorageService>(),
              tracksRepository: tracksRepository,
              playlistsRepository: playlistsRepository,
            );
            final protectionReady = Platform.isAndroid
                ? playbackRepository.enableBluetoothProtection()
                : Future<void>.value();
            final ready = tracksRepository.initialized.then((_) async {
              await protectionReady;
              await playlistsRepository.refreshMostPlayed();
              await playbackRepository.restoreLastTrack(
                tracksRepository.tracks,
              );
            });
            handler?.attach(
              playbackRepository,
              context.read<MusicPlayerService>(),
              ready: ready,
            );
            handler?.connectHomeWidget((address) async {
              await ready;
              final guard = playbackRepository.protection;
              if (address != null &&
                  guard != null &&
                  !await guard.prepare(autoplayAddress: address)) {
                return;
              }
              if (playbackRepository.currentTrack.value != null) {
                playbackRepository.play();
              } else if (tracksRepository.tracks.isNotEmpty) {
                await playbackRepository.setQueue(tracksRepository.tracks);
              }
            });
            return playbackRepository;
          },
        ),

        // ---------- VIEW MODELS ----------
        ChangeNotifierProvider(
          create: (context) => StudioPreview(
            context.read<PlaybackRepository>(),
            protection: context.read<PlaybackRepository>().protection,
          ),
        ),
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
            playbackRepository: context.read<PlaybackRepository>(),
          ),
        ),
        ChangeNotifierProvider(
          create: (context) => PlaylistViewModel(
            storage: context.read<StorageService>(),
            repository: context.read<PlaylistsRepository>(),
            playbackRepository: context.read<PlaybackRepository>(),
          ),
        ),
        ChangeNotifierProvider(
          create: (context) => SettingsViewModel(
            onFadeChanged: (seconds) =>
                context.read<PlaybackRepository>().crossfadeSeconds = seconds,
            storageService: context.read<StorageService>(),
            tracksRepository: context.read<TracksRepository>(),
            playlistsRepository: context.read<PlaylistsRepository>(),
          ),
        ),
        Provider(
          lazy: false,
          create: BackupSchedule.new,
          dispose: (_, schedule) => schedule.dispose(),
        ),
      ],
      child: HomeScreen(),
    ),
  );
}
