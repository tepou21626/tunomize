import 'package:tunomize/ui/core/hover_title.dart';
import 'package:tunomize/ui/collection/widgets/collection_screen.dart';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:tunomize/ui/core/album_accent.dart';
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
import 'package:tunomize/ui/playlists/widgets/system_playlist_icon.dart';
import 'package:tunomize/ui/playlists/widgets/playlist_artwork.dart';

import 'listening_stats.dart';

class HomeLanding extends StatelessWidget {
  const HomeLanding({
    super.key,
    this.order,
    required this.onNavigate,
    required this.onPlaylist,
  });
  final List<String>? order;
  final ValueChanged<int> onNavigate;
  final ValueChanged<int> onPlaylist;

  @override
  Widget build(BuildContext context) {
    final library = context.watch<CollectionViewModel>();
    final model = context.watch<PlaylistViewModel>();
    final playlists = model.playlists;
    final lastPlayed = model.lastPlayedPlaylist;
    final songs = library.tracks;
    final colors = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final day =
        DateTime.utc(now.year, now.month, now.day).millisecondsSinceEpoch ~/
        Duration.millisecondsPerDay;
    final genres = <String, String>{};
    for (final track in songs) {
      for (final raw in track.genres ?? const <String>[]) {
        final name = raw.trim();
        if (name.isNotEmpty) genres[name.toLowerCase()] ??= name;
      }
    }
    final keys = genres.keys.toList()..sort();
    final random = math.Random(day);
    final genre = keys.isEmpty ? null : keys[random.nextInt(keys.length)];
    List<Track> queue(Iterable<Track> tracks) =>
        (tracks.toList()..shuffle(random)).take(30).toList();
    final sections = [
      if (songs.isNotEmpty) ('Daily picks', null, queue(songs)),
      if (genre != null)
        (
          'Genre of the day',
          genres[genre],
          queue(
            songs.where(
              (track) =>
                  track.genres?.any((g) => g.trim().toLowerCase() == genre) ??
                  false,
            ),
          ),
        ),
    ];

    Widget heading(
      String label,
      String action,
      int page, {
      String? genreName,
    }) => Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 6),
      child: Row(
        children: [
          Expanded(
            child: Wrap(
              spacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  label,
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
                if (genreName != null)
                  DesktopHover.item(
                    child: ActionChip(
                      mouseCursor: windowsClickCursor,
                      label: Text(genreName, overflow: TextOverflow.ellipsis),
                      onPressed: () =>
                          context.read<OpenCollection>()(3, genreName),
                    ),
                  ),
              ],
            ),
          ),
          if (genreName == null)
            TextButton(onPressed: () => onNavigate(page), child: Text(action)),
        ],
      ),
    );

    final blocks = <String, List<Widget>>{
      if (order != null)
        'Listening statistics': [
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: StatsSummary(songs),
          ),
        ],
      'Spotlight': [
        _SoftEdges(
          child: _Spotlight(
            library: library,
            openSettings: () => onNavigate(2),
          ),
        ),
      ],
      for (final (label, genreName, picks) in sections)
        label: [
          heading(label, 'Your library', 1, genreName: genreName),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = (constraints.maxWidth ~/ 290).clamp(1, 3);
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (var i = 0; i < math.min(6, picks.length); i++)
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
      'Playlists': [
        heading('Playlists', 'View all', 3),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final list in playlists.take(9))
              DesktopHover.item(
                child: ActionChip(
                  mouseCursor: windowsClickCursor,
                  avatar: list.isSystemPlaylist
                      ? SystemPlaylistIcon(list, compact: true)
                      : PlaylistArtwork(list, size: 20),
                  label: Text(list.name, overflow: TextOverflow.ellipsis),
                  onPressed: () => onPlaylist(list.id),
                ),
              ),
          ],
        ),
      ],
      if (lastPlayed != null)
        'Last played playlist': [
          Padding(
            padding: const EdgeInsets.only(top: 16, bottom: 10),
            child: Text(
              'Last played playlist',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          DesktopHover.item(
            child: Material(
              color: colors.surfaceContainer,
              borderRadius: BorderRadius.circular(18),
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                leading: lastPlayed.isSystemPlaylist
                    ? SystemPlaylistIcon(lastPlayed)
                    : PlaylistArtwork(lastPlayed),
                title: Text(
                  lastPlayed.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => onPlaylist(lastPlayed.id),
              ),
            ),
          ),
        ],
    };
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
      children: [for (final key in order ?? blocks.keys) ...?blocks[key]],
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
    return ValueListenableBuilder(
      valueListenable: player.selectedAlbumCover,
      builder: (context, cover, _) => FutureBuilder<Color?>(
        future: cover == null || cover.isEmpty ? null : coverColor(cover),
        builder: (context, snapshot) => _banner(
          context,
          player,
          cover,
          snapshot.connectionState == ConnectionState.none
              ? null
              : snapshot.data,
        ),
      ),
    );
  }

  Widget _banner(
    BuildContext context,
    PlayerViewModel player,
    Uint8List? cover,
    Color? accent,
  ) {
    final theme = Theme.of(context).colorScheme;
    final songs = library.tracks;
    final empty = songs.isEmpty;
    return ValueListenableBuilder(
      valueListenable: player.selectedTrack,
      builder: (context, track, _) => ValueListenableBuilder(
        valueListenable: player.selectedTrackStatus,
        builder: (context, status, _) {
          final playing = track != null && status == TrackStatus.PLAYING;
          final tint = track == null ? null : accent;
          final light = tint != null && tint.computeLuminance() > .179;
          final colors = tint == null
              ? theme
              : theme.copyWith(
                  primary: tint,
                  onPrimary: light ? Colors.black : Colors.white,
                  primaryContainer: light ? Colors.black87 : Colors.white,
                );
          final end = tint == null
              ? (playing ? colors.tertiary : colors.secondary)
              : Color.lerp(tint, light ? Colors.white : Colors.black, .36)!;
          Widget playTarget(Widget child, {double radius = 12}) => track == null
              ? child
              : DesktopHover(
                  overlay: false,
                  child: Stack(
                    children: [
                      child,
                      Positioned.fill(
                        child: Material(
                          type: MaterialType.transparency,
                          child: InkWell(
                            mouseCursor: SystemMouseCursors.click,
                            hoverColor: colors.onPrimary.withValues(alpha: .10),
                            highlightColor: colors.onPrimary.withValues(
                              alpha: .18,
                            ),
                            splashColor: colors.onPrimary.withValues(
                              alpha: .24,
                            ),
                            onTap: player.toggleTrackStatus,
                            borderRadius: BorderRadius.circular(radius),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
          return AnimatedContainer(
            duration: motionDuration(context, 500),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(26),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  colors.primary,
                  Color.lerp(colors.primary, end, .4)!,
                  end,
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
                      color: colors.onPrimary.withValues(alpha: .14),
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
                                  style: TextStyle(
                                    color: colors.onPrimary,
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
                                      HoverTitle(
                                        name:
                                            track?.title ??
                                            (empty
                                                ? 'Your music starts here'
                                                : 'Find your next song'),
                                        tooltip: playing ? 'Pause' : 'Resume',
                                        onTap: track == null
                                            ? null
                                            : player.toggleTrackStatus,
                                        accent: colors.onPrimary.withValues(
                                          alpha: .78,
                                        ),
                                        style: TextStyle(
                                          color: colors.onPrimary,
                                          fontWeight: FontWeight.w800,
                                          fontSize: side < 100 ? 24 : 34,
                                          height: 1.1,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      if (track != null)
                                        Theme(
                                          data: Theme.of(context).copyWith(
                                            colorScheme: colors.copyWith(
                                              primary: colors.primaryContainer,
                                              tertiary: colors.onPrimary,
                                              surface: colors.primary,
                                            ),
                                          ),
                                          child: SongMetadata(
                                            track: track,
                                            textStyle: TextStyle(
                                              color: colors.onPrimary,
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
                                          style: TextStyle(
                                            color: colors.onPrimary,
                                            fontSize: 15,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 18),
                                FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: colors.onPrimary,
                                    foregroundColor: colors.primary,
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
                              child: playTarget(
                                Container(
                                  width: side,
                                  height: side,
                                  decoration: BoxDecoration(
                                    color: colors.primaryContainer,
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
                                        ? Icon(
                                            Icons.album_rounded,
                                            color: colors.onPrimaryContainer,
                                            size: 64,
                                          )
                                        : Image.memory(
                                            cover,
                                            key: ObjectKey(cover),
                                            width: side,
                                            height: side,
                                            fit: BoxFit.cover,
                                            errorBuilder: (_, _, _) => Icon(
                                              Icons.album_rounded,
                                              color: colors.onPrimaryContainer,
                                              size: 64,
                                            ),
                                          ),
                                  ),
                                ),
                                radius: 18,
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

class _SoftEdges extends StatelessWidget {
  const _SoftEdges({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    Widget fade(Axis axis, Widget content) => ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) {
        final horizontal = axis == Axis.horizontal;
        final edge = math.min(
          .5,
          16 / (horizontal ? bounds.width : bounds.height),
        );
        return LinearGradient(
          begin: horizontal ? Alignment.centerLeft : Alignment.topCenter,
          end: horizontal ? Alignment.centerRight : Alignment.bottomCenter,
          colors: const [
            Colors.transparent,
            Colors.white,
            Colors.white,
            Colors.transparent,
          ],
          stops: [0, edge, 1 - edge, 1],
        ).createShader(bounds);
      },
      child: content,
    );

    return fade(Axis.vertical, fade(Axis.horizontal, child));
  }
}
