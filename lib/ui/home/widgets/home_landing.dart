import 'dart:math' as math;
import 'package:tunomize/ui/core/song_row_content.dart';

import 'package:tunomize/ui/core/desktop_hover.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'package:tunomize/ui/core/playback_motion.dart';
import 'package:tunomize/ui/core/track_artwork_widget.dart';
import 'package:tunomize/ui/player/player_view_model.dart';
import 'package:tunomize/ui/playlists/playlist_view_model.dart';

class HomeLanding extends StatelessWidget {
  const HomeLanding({
    super.key,
    required this.onNavigate,
    required this.onPlaylist,
  });
  final ValueChanged<int> onNavigate;
  final ValueChanged<int> onPlaylist;

  @override
  Widget build(BuildContext context) {
    final library = context.watch<CollectionViewModel>();
    final playlists = context.watch<PlaylistViewModel>().playlists;
    final songs = library.tracks;
    final colors = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final day =
        DateTime.utc(now.year, now.month, now.day).millisecondsSinceEpoch ~/
        Duration.millisecondsPerDay;
    final count = math.min(6, songs.length);
    final picks = List.generate(
      count,
      (i) => songs[(day + i * songs.length ~/ count) % songs.length],
    );

    Widget heading(String label, String action, int page) => Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          TextButton(onPressed: () => onNavigate(page), child: Text(action)),
        ],
      ),
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
      children: [
        _Spotlight(library: library, openSettings: () => onNavigate(2)),
        if (songs.isNotEmpty) ...[
          heading('Daily picks', 'Your library', 1),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = (constraints.maxWidth ~/ 290).clamp(1, 3);
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (var i = 0; i < count; i++)
                    Builder(
                      builder: (context) {
                        final track = picks[i];
                        return SizedBox(
                          width:
                              (constraints.maxWidth - 10 * (columns - 1)) /
                              columns,
                          child: DesktopHover.item(
                            child: Material(
                              color: colors.surfaceContainer,
                              borderRadius: BorderRadius.circular(18),
                              clipBehavior: Clip.antiAlias,
                              child: ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                leading: TrackArtworkWidget(
                                  track: track,
                                  colorIndex: i,
                                ),
                                title: Text(
                                  track.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                subtitle: SongMetadata(track: track),
                                trailing: Icon(
                                  Icons.play_arrow_rounded,
                                  color: colors.primary,
                                ),
                                onTap: () =>
                                    library.selectTrack(i, source: picks),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                ],
              );
            },
          ),
        ],
        heading('Playlists', 'View all', 3),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final list in playlists.take(9))
              DesktopHover.item(
                child: ActionChip(
                  mouseCursor: windowsClickCursor,
                  avatar: Icon(
                    list.isLikedSongs
                        ? Icons.favorite_rounded
                        : list.isMostPlayed
                        ? Icons.local_fire_department_rounded
                        : list.isMostRecent
                        ? Icons.history_rounded
                        : Icons.queue_music_rounded,
                    color: colors.primary,
                  ),
                  label: Text(list.name, overflow: TextOverflow.ellipsis),
                  onPressed: () => onPlaylist(list.id),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _Spotlight extends StatelessWidget {
  const _Spotlight({required this.library, required this.openSettings});
  final CollectionViewModel library;
  final VoidCallback openSettings;

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerViewModel>();
    final songs = library.tracks;
    final empty = songs.isEmpty;
    return ValueListenableBuilder(
      valueListenable: player.selectedTrack,
      builder: (context, track, _) => ValueListenableBuilder(
        valueListenable: player.selectedTrackStatus,
        builder: (context, status, _) {
          final playing = track != null && status == TrackStatus.PLAYING;
          final cover = player.selectedAlbumCover.value;
          return AnimatedContainer(
            duration: motionDuration(context, 500),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(26),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: playing
                    ? const [
                        Color(0xff30175f),
                        Color(0xff6041c4),
                        Color(0xffca568d),
                      ]
                    : const [
                        Color(0xff211741),
                        Color(0xff5036a4),
                        Color(0xff346e93),
                      ],
              ),
            ),
            child: Stack(
              alignment: Alignment.centerRight,
              children: [
                Positioned.fill(
                  child: FractionallySizedBox(
                    alignment: Alignment.centerRight,
                    widthFactor: .58,
                    heightFactor: .83,
                    child: PlaybackWave(
                      playing: playing,
                      color: Colors.white.withValues(alpha: .14),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(22),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final side = constraints.maxWidth < 420 ? 84.0 : 146.0;
                      return Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  track == null
                                      ? 'TUNOMIZE'
                                      : playing
                                      ? 'NOW PLAYING'
                                      : 'PAUSED',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 11,
                                    letterSpacing: 2,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                AnimatedSwitcher(
                                  duration: motionDuration(context, 350),
                                  layoutBuilder: (current, previous) => Stack(
                                    alignment: Alignment.centerLeft,
                                    children: [...previous, ?current],
                                  ),
                                  child: Column(
                                    key: ValueKey(track?.path),
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        track?.title ??
                                            (empty
                                                ? 'Your music starts here'
                                                : 'Find your next song'),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w800,
                                          fontSize: side < 100 ? 24 : 34,
                                          height: 1.1,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      if (track != null)
                                        Theme(
                                          data: Theme.of(context).copyWith(
                                            colorScheme: Theme.of(context)
                                                .colorScheme
                                                .copyWith(
                                                  primary: const Color(
                                                    0xffffd6ee,
                                                  ),
                                                  tertiary: Colors.white,
                                                  surface: const Color(
                                                    0xff30175f,
                                                  ),
                                                ),
                                          ),
                                          child: SongMetadata(
                                            track: track,
                                            textStyle: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 15,
                                            ),
                                          ),
                                        )
                                      else
                                        Text(
                                          (empty
                                              ? 'Choose a music folder in settings.'
                                              : '${songs.length} ${songs.length == 1 ? "song" : "songs"} in your library'),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 15,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 18),
                                FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: Colors.white,
                                    foregroundColor: const Color(0xff422794),
                                  ),
                                  onPressed: track != null
                                      ? player.toggleTrackStatus
                                      : empty
                                      ? openSettings
                                      : () => library.selectTrack(
                                          math.Random().nextInt(songs.length),
                                        ),
                                  icon: track != null
                                      ? PlaybackIcon(playing: playing)
                                      : Icon(
                                          empty
                                              ? Icons.folder_open_rounded
                                              : Icons.casino_outlined,
                                        ),
                                  label: Text(
                                    track != null
                                        ? playing
                                              ? 'Pause'
                                              : 'Resume'
                                        : empty
                                        ? 'Settings'
                                        : 'Surprise me',
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (track != null && constraints.maxWidth >= 270) ...[
                            const SizedBox(width: 14),
                            AnimatedScale(
                              duration: motionDuration(context, 420),
                              curve: Curves.easeOutCubic,
                              scale: playing ? 1 : .9,
                              child: Container(
                                width: side,
                                height: side,
                                decoration: BoxDecoration(
                                  color: const Color(0xff30215f),
                                  borderRadius: BorderRadius.circular(18),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Colors.black26,
                                      blurRadius: 18,
                                      offset: Offset(0, 8),
                                    ),
                                  ],
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: AnimatedSwitcher(
                                  duration: motionDuration(context, 400),
                                  child: cover == null || cover.isEmpty
                                      ? const Icon(
                                          Icons.album_rounded,
                                          color: Colors.white70,
                                          size: 64,
                                        )
                                      : Image.memory(
                                          cover,
                                          key: ObjectKey(cover),
                                          width: side,
                                          height: side,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, _, _) => const Icon(
                                            Icons.album_rounded,
                                            color: Colors.white70,
                                            size: 64,
                                          ),
                                        ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
