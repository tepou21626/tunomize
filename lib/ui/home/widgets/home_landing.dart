import 'package:tunomize/ui/core/current_track_highlight.dart';
import 'package:tunomize/data/services/database_service.dart';
import 'package:tunomize/domain/discovery.dart';
import 'package:flutter/gestures.dart';
import 'package:tunomize/data/repositories/playback_repository.dart';
import 'package:tunomize/ui/core/section_title.dart';
import 'package:tunomize/ui/core/overflow_label.dart';
import 'home_tile.dart';
import 'package:tunomize/ui/core/section_reveal.dart';
import 'package:tunomize/ui/core/hover_title.dart';
import 'package:tunomize/ui/collection/widgets/collection_screen.dart';
import 'package:tunomize/data/services/options.dart';
import 'dart:math' as math;
import 'package:tunomize/ui/core/ui_metrics.dart';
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
import 'discovery_screen.dart';

class HomeLanding extends StatefulWidget {
  const HomeLanding({
    super.key,
    this.order,
    this.visits,
    this.onCustomize,
    required this.onNavigate,
    required this.onPlaylist,
  });
  final List<String>? order;
  final Listenable? visits;
  final VoidCallback? onCustomize;
  final ValueChanged<int> onNavigate;
  final ValueChanged<int> onPlaylist;

  @override
  State<HomeLanding> createState() => _HomeLandingState();
}

class _HomeLandingState extends State<HomeLanding> {
  Future<List<Map<String, Object?>>>? history;

  @override
  void initState() {
    super.initState();
    widget.visits?.addListener(_refresh);
  }

  @override
  void didUpdateWidget(HomeLanding oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.visits != widget.visits) {
      oldWidget.visits?.removeListener(_refresh);
      widget.visits?.addListener(_refresh);
    }
  }

  @override
  void dispose() {
    widget.visits?.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    setState(() => history = null);
  }

  @override
  Widget build(BuildContext context) {
    const mixes = {
      'On repeat',
      'Made for you',
      'Forgotten favorites',
      'Rediscover an album',
    };
    if (Option.private.enabled || widget.order?.any(mixes.contains) != true) {
      return content(context, null);
    }
    return FutureBuilder(
      future: history ??= context.read<DatabaseService?>()?.playEvents(),
      builder: (_, snapshot) => content(
        context,
        !snapshot.hasData && snapshot.connectionState == ConnectionState.waiting
            ? null
            : snapshot.data ?? const [],
      ),
    );
  }

  Widget content(BuildContext context, List<Map<String, Object?>>? events) {
    return ValueListenableBuilder<int>(
      valueListenable: context.watch<CollectionViewModel>().playCountRevision,
      builder: (context, _, _) => _sections(context, events),
    );
  }

  Widget _sections(BuildContext context, List<Map<String, Object?>>? events) {
    final HomeLanding(:order, :onCustomize, :onNavigate, :onPlaylist) = widget;
    final library = context.watch<CollectionViewModel>();
    final model = context.watch<PlaylistViewModel>();
    final playlists = model.playlists;
    final lastPlayed = model.lastPlayedPlaylist;
    final songs = library.tracks;
    int columnsFor(double width) => (width ~/ 290).clamp(1, 3);
    double tileWidth(double width) {
      final columns = columnsFor(width);
      return (width - 10 * (columns - 1)) / columns;
    }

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
      padding: const EdgeInsets.only(
        top: UiMetrics.sectionGap,
        bottom: UiMetrics.gap,
      ),
      child: Row(
        children: [
          Expanded(
            child: Wrap(
              spacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SectionTitle(
                  label,
                  genreName != null
                      ? Icons.category_rounded
                      : page == 3
                      ? Icons.queue_music_rounded
                      : Icons.wb_sunny_rounded,
                  alternate: genreName != null,
                ),
                if (genreName != null)
                  DesktopHover.item(
                    child: ActionChip(
                      mouseCursor: windowsClickCursor,
                      label: OverflowLabel(
                        genreName,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onPressed: () =>
                          context.read<OpenCollection>()(3, genreName),
                    ),
                  ),
              ],
            ),
          ),
          if (genreName == null)
            TextButton.icon(
              onPressed: () => onNavigate(page),
              label: Text(action),
              iconAlignment: IconAlignment.end,
              icon: const Icon(Icons.arrow_forward_rounded, size: 16),
            ),
        ],
      ),
    );

    final playback = context.read<PlaybackRepository?>();
    final byPath = {
      if (order != null || lastPlayed != null)
        for (final t in songs) t.path: t,
    };
    int songCount(Iterable<String> paths) =>
        paths.where(byPath.containsKey).length;
    final lastPlayedCount = lastPlayed == null
        ? 0
        : songCount(lastPlayed.trackPaths);
    final recent = playback == null || Option.private.enabled
        ? <Track>[]
        : playback.recentlyPlayed
              .map((p) => byPath[p])
              .whereType<Track>()
              .take(12)
              .toList();
    final liked = <String, int>{};
    if (order?.contains('Favorite artists') == true) {
      for (final track in songs) {
        if (model.isLiked(track)) {
          liked.update(track.artist, (n) => n + 1, ifAbsent: () => 1);
        }
      }
    }
    final artists = liked.keys.toList()
      ..sort((a, b) => liked[b]!.compareTo(liked[a]!));
    final added = <Track>[];
    if (order?.contains('Recently added') == true) {
      final seen = <String>{};
      for (final t
          in (songs.toList()..sort((a, b) => b.addedAt.compareTo(a.addedAt)))) {
        if (seen.add(t.album?.trim().isNotEmpty == true ? t.album! : t.path)) {
          added.add(t);
        }
        if (added.length == 12) break;
      }
    }
    Widget shelf(
      String label,
      List<Track> items, {
      bool portraits = false,
      bool albums = false,
    }) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 24, bottom: 12),
          child: SectionTitle(
            label,
            portraits
                ? Icons.favorite_rounded
                : albums
                ? Icons.album_rounded
                : Icons.history_rounded,
          ),
        ),
        SizedBox(
          height: _ShelfCard.height(context),
          child: HomeCardRow(
            itemCount: items.length,
            itemBuilder: (_, i) {
              final t = items[i];
              final portrait = portraits
                  ? library.artistByName(t.artist)?.image
                  : null;
              final artwork = TrackArtworkWidget(
                track: t,
                colorIndex: i,
                size: 124,
              );
              final album = albums && t.album?.trim().isNotEmpty == true;
              final card = _ShelfCard(
                title: portraits
                    ? t.artist
                    : album
                    ? t.album!
                    : t.title,
                subtitle: portraits ? null : t.artist,
                onTap: () {
                  if (portraits) {
                    context.read<OpenCollection>()(1, t.artist);
                  } else if (album) {
                    context.read<OpenCollection>()(2, t.album!);
                  } else {
                    library.selectTrack(i, source: items);
                  }
                },
                artwork: portraits
                    ? ClipOval(
                        child: portrait == null
                            ? artwork
                            : Image.memory(
                                portrait,
                                width: 124,
                                height: 124,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => artwork,
                              ),
                      )
                    : artwork,
              );
              return portraits || album
                  ? card
                  : CurrentTrackHighlight(track: t, child: card);
            },
          ),
        ),
      ],
    );
    final mixes = <String, List<Track>>{};
    if (events != null && order != null && songs.isNotEmpty) {
      final counts = <String, int>{};
      final cutoff = DateTime(now.year, now.month, now.day - 29);
      for (final event in events) {
        final date = DateTime.tryParse(event['day'] as String);
        final path = event['path'] as String;
        if (date != null && !date.isBefore(cutoff)) {
          counts[path] = (counts[path] ?? 0) + 1;
        }
      }
      final repeated = songs.where((t) => (counts[t.path] ?? 0) > 1).toList()
        ..sort((a, b) => counts[b.path]!.compareTo(counts[a.path]!));
      final artists = {
        for (final t in songs)
          if (counts.containsKey(t.path) || model.isLiked(t)) t.artist,
      };
      mixes['On repeat'] = repeated.take(12).toList();
      final onRepeat = mixes['On repeat']!.map((t) => t.path).toSet();
      final familiar = songs.where((t) => artists.contains(t.artist));
      final alternatives = familiar.where((t) => !onRepeat.contains(t.path));
      mixes['Made for you'] = queue(
        order.contains('On repeat') && alternatives.isNotEmpty
            ? alternatives
            : familiar,
      );
      if (order.contains('Forgotten favorites') ||
          order.contains('Rediscover an album')) {
        final picks = discoveryMixes(
          songs,
          events,
          model.isLiked,
          random: math.Random(day),
        );
        mixes['Forgotten favorites'] = picks['Forgotten favorites']!;
        mixes['Rediscover an album'] =
            picks['Album roulette']?.take(1).toList() ?? [];
      }
    }
    final blocks = <String, List<Widget>>{
      if (songs.isNotEmpty && order != null)
        'Discover': [
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: HomeTile(
              leading: const CircleAvatar(child: Icon(Icons.explore_outlined)),
              title: 'Discover',
              subtitle: const Text('Song radio, deep cuts and album roulette'),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => const DiscoveryScreen(),
                ),
              ),
            ),
          ),
        ],
      for (final entry in mixes.entries)
        if (entry.value.isNotEmpty && order!.contains(entry.key))
          entry.key: [
            shelf(
              entry.key,
              entry.value,
              albums: entry.key == 'Rediscover an album',
            ),
          ],
      if (recent.isNotEmpty)
        'Recently played': [shelf('Recently played', recent)],
      if (artists.isNotEmpty)
        'Favorite artists': [
          shelf('Favorite artists', [
            for (final a in artists.take(12))
              songs.firstWhere((t) => t.artist == a),
          ], portraits: true),
        ],
      if (added.isNotEmpty)
        'Recently added': [shelf('Recently added', added, albums: true)],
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
              final quick =
                  label == 'Daily picks' &&
                  order != null &&
                  constraints.maxWidth >= 280;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (var i = 0; i < math.min(6, picks.length); i++)
                    Builder(
                      builder: (context) {
                        final track = picks[i];
                        return SizedBox(
                          width: quick
                              ? (constraints.maxWidth - 10) / 2
                              : tileWidth(constraints.maxWidth),
                          child: CurrentTrackHighlight(
                            track: track,
                            child: quick
                                ? DesktopHover.item(
                                    child: Card(
                                      margin: EdgeInsets.zero,
                                      child: InkWell(
                                        mouseCursor:
                                            WidgetStateMouseCursor.clickable,
                                        onTap: () => library.selectTrack(
                                          i,
                                          source: picks,
                                        ),
                                        child: Padding(
                                          padding: const EdgeInsets.all(8),
                                          child: Row(
                                            children: [
                                              TrackArtworkWidget(
                                                track: track,
                                                colorIndex: i,
                                                size: 42,
                                              ),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      track.title,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: Theme.of(
                                                        context,
                                                      ).textTheme.titleSmall,
                                                    ),
                                                    Text(
                                                      track.artist,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: Theme.of(
                                                        context,
                                                      ).textTheme.bodySmall,
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  )
                                : HomeTile(
                                    leading: TrackArtworkWidget(
                                      track: track,
                                      colorIndex: i,
                                    ),
                                    title: track.title,
                                    subtitle: SongMetadata(track: track),
                                    trailing: Icons.play_arrow_rounded,
                                    onTap: () =>
                                        library.selectTrack(i, source: picks),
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
        if (order != null)
          SizedBox(
            height: _ShelfCard.height(context),
            child: HomeCardRow(
              itemCount: math.min(playlists.length, 12),
              itemBuilder: (_, i) {
                final list = playlists[i];
                final count = songCount(list.trackPaths);
                final tracks = list.trackPaths
                    .map((p) => byPath[p])
                    .whereType<Track>()
                    .take(4)
                    .toList();
                return _ShelfCard(
                  title: list.name,
                  subtitle: count == 1 ? '1 song' : '$count songs',
                  onTap: () => onPlaylist(list.id),
                  artwork: SizedBox.square(
                    dimension: 124,
                    child: list.image != null
                        ? PlaylistArtwork(list, size: 124)
                        : tracks.isEmpty
                        ? ColoredBox(
                            color: Theme.of(
                              context,
                            ).colorScheme.secondaryContainer,
                            child: Center(
                              child: list.isSystemPlaylist
                                  ? SystemPlaylistIcon(list)
                                  : const Icon(Icons.queue_music_rounded),
                            ),
                          )
                        : tracks.length == 1
                        ? TrackArtworkWidget(
                            track: tracks.first,
                            colorIndex: i,
                            size: 124,
                          )
                        : Wrap(
                            runAlignment: WrapAlignment.center,
                            children: [
                              for (
                                int j = 0;
                                j < (tracks.length == 2 ? 2 : 4);
                                j++
                              )
                                TrackArtworkWidget(
                                  track: tracks[j % tracks.length],
                                  colorIndex: i + j,
                                  size: 62,
                                ),
                            ],
                          ),
                  ),
                );
              },
            ),
          )
        else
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
                    label: OverflowLabel(
                      list.name,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onPressed: () => onPlaylist(list.id),
                  ),
                ),
            ],
          ),
      ],
      if (lastPlayed != null)
        'Last played playlist': [
          Padding(
            padding: const EdgeInsets.only(top: 24, bottom: 12),
            child: const SectionTitle(
              'Last played playlist',
              Icons.history_rounded,
              alternate: true,
            ),
          ),
          HomeTile(
            leading: lastPlayed.isSystemPlaylist
                ? SystemPlaylistIcon(lastPlayed)
                : PlaylistArtwork(lastPlayed),
            title: lastPlayed.name,
            subtitle: Text(
              lastPlayedCount == 1 ? '1 track' : '$lastPlayedCount tracks',
            ),
            onTap: () => onPlaylist(lastPlayed.id),
          ),
        ],
    };
    return SectionReveal(
      builder: (reveal) => ListView(
        padding: const EdgeInsets.fromLTRB(
          UiMetrics.inset,
          UiMetrics.gap,
          UiMetrics.inset,
          28,
        ),
        children: [
          for (final (i, key)
              in (order ?? blocks.keys).where(blocks.containsKey).indexed)
            KeyedSubtree(
              key: ValueKey(key),
              child: reveal(
                i,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: blocks[key]!,
                ),
              ),
            ),
          if (onCustomize != null)
            Padding(
              padding: const EdgeInsets.only(top: 24),
              child: OutlinedButton.icon(
                onPressed: onCustomize,
                icon: const Icon(Icons.tune_rounded),
                label: const Text('Customize home'),
              ),
            ),
        ],
      ),
    );
  }
}

class _ShelfCard extends StatelessWidget {
  const _ShelfCard({
    required this.title,
    required this.subtitle,
    required this.artwork,
    required this.onTap,
  });
  final String title;
  final String? subtitle;
  final Widget artwork;
  final VoidCallback onTap;
  static double height(BuildContext context) =>
      160 + MediaQuery.textScalerOf(context).scale(44);
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 144,
      child: Material(
        color: theme.colorScheme.surfaceContainerLow.withValues(alpha: .65),
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          mouseCursor: windowsClickCursor,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: subtitle == null
                  ? CrossAxisAlignment.center
                  : CrossAxisAlignment.stretch,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(15),
                  child: artwork,
                ),
                const SizedBox(height: 10),
                OverflowLabel(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 3),
                  OverflowLabel(
                    subtitle!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class HomeCardRow extends StatefulWidget {
  const HomeCardRow({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
  });
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  @override
  State<HomeCardRow> createState() => _HomeCardRowState();
}

class _HomeCardRowState extends State<HomeCardRow> {
  final controller = ScrollController();

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final behavior = ScrollConfiguration.of(context);
    final list = ListView.separated(
      controller: controller,
      scrollDirection: Axis.horizontal,
      itemCount: widget.itemCount,
      separatorBuilder: (_, _) => const SizedBox(width: 12),
      itemBuilder: (context, index) =>
          DesktopHover.item(child: widget.itemBuilder(context, index)),
    );
    if (Theme.of(context).platform != TargetPlatform.windows) return list;
    return ScrollConfiguration(
      behavior: behavior.copyWith(
        scrollbars: false,
        pointerAxisModifiers: const {},
        dragDevices: {...behavior.dragDevices, PointerDeviceKind.mouse},
      ),
      child: Scrollbar(
        controller: controller,
        thumbVisibility: true,
        interactive: true,
        child: list,
      ),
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
                                        OverflowLabel(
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
                                            filterQuality: FilterQuality.high,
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
