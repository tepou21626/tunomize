part of 'clips_dialog.dart';

class ClipsScreen extends StatefulWidget {
  const ClipsScreen({super.key});

  @override
  State<ClipsScreen> createState() => _ClipsScreenState();
}

class _ClipsScreenState extends State<ClipsScreen> {
  String filter = '';
  final selected = <SongClip>[];
  final preferences = SharedPreferences.getInstance();

  @override
  Widget build(BuildContext context) {
    final library = context.read<TracksRepository>();
    final player = context.read<PlaybackRepository>();
    return FutureBuilder(
      future: preferences,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(child: Text('Could not load clips'));
        }
        final prefs = snapshot.data;
        if (prefs == null) {
          return const Center(child: CircularProgressIndicator());
        }
        return ListenableBuilder(
          listenable: Listenable.merge([
            _clipRevision,
            library.isInit,
            player.currentTrack,
            player.queueChanged,
            player.activeTrackDuration,
          ]),
          builder: (context, _) {
            final all = _readClips(prefs);
            final details = {for (final c in all) c: _Details(prefs, c)};
            late final playlists = context.read<PlaylistsRepository>();
            final filters = <String>{
              '',
              'Battle ranking',
              for (final d in details.values) ...[
                for (final l in Track.parseTags(d.lists)) 'Playlist · $l',
                for (final t in Track.parseTags(d.tags)) 'Tag · $t',
              ],
            };
            final active = filters.contains(filter) ? filter : '';
            final clips = all.where((c) {
              final d = details[c]!;
              return active.isEmpty ||
                  active == 'Battle ranking' ||
                  Track.parseTags(
                    d.lists,
                  ).any((l) => active == 'Playlist · $l') ||
                  Track.parseTags(d.tags).any((t) => active == 'Tag · $t');
            }).toList();
            int wins(SongClip c) => prefs.getInt('wins.${_id(c)}') ?? 0;
            if (active == 'Battle ranking') {
              clips.sort((a, b) => wins(b).compareTo(wins(a)));
            }
            selected.removeWhere((c) => !clips.contains(c));
            final songs = {for (final song in library.tracks) song.path: song};
            final current = player.currentTrack.value?.clone();
            if (current != null) {
              if (player.activeTrackDuration.value > Duration.zero) {
                current.duration = player.activeTrackDuration.value;
              }
              songs[current.path] = current;
            }
            final playable = [
              for (final clip in clips)
                if (songs[clip.path] case final song?
                    when song.duration.inMilliseconds >= clip.end)
                  (song, clip),
            ];
            final pool = songs.values
                .where((s) => s.duration > Duration.zero)
                .toList();
            final byClip = {for (final e in playable) e.$2: e};
            final chosen = [
              for (final c in selected)
                if (byClip[c] case final entry?) entry,
            ];
            final batch = chosen.isEmpty ? playable : chosen;
            void play(List<_Entry> items) {
              if (items.isEmpty) {
                _notice(context, 'No matching clips.');
                return;
              }
              player.playClips(items);
            }

            void discover(String mode) async {
              final rng = Random();
              _Entry random() {
                final s = pool[rng.nextInt(pool.length)];
                return (s, randomClip(s, random: rng));
              }

              switch (mode) {
                case 'Clip Radio':
                  player.playClips([random()], radio: random);
                case 'Daily Mix':
                  final date = DateTime.now();
                  final seed = Random(
                    date.year * 10000 + date.month * 100 + date.day,
                  );
                  final favorites = playable.toList()..shuffle(seed);
                  final rest = pool.toList()..shuffle(seed);
                  play(
                    [
                      ...favorites.take(6),
                      for (final s in rest.take(6))
                        (s, randomClip(s, random: seed)),
                    ]..shuffle(seed),
                  );
                case 'Smart Highlights':
                  final hits = <(_Entry, int)>[];
                  for (final s in pool) {
                    final counts = player.rewinds[s.path];
                    if (counts == null) continue;
                    final best = counts.entries.reduce(
                      (a, b) => a.value >= b.value ? a : b,
                    );
                    final start = best.key * 5000;
                    if (start < s.duration.inMilliseconds) {
                      hits.add((
                        (
                          s,
                          (
                            path: s.path,
                            start: start,
                            end: min(start + 15000, s.duration.inMilliseconds),
                          ),
                        ),
                        best.value,
                      ));
                    }
                  }
                  hits.sort((a, b) => b.$2.compareTo(a.$2));
                  if (hits.isEmpty) {
                    _notice(
                      context,
                      'Rewind a song by at least 3 seconds to suggest moments this session.',
                    );
                    return;
                  }
                  play(hits.map((h) => h.$1).toList());
                case 'Album Preview':
                case 'Playlist Highlights':
                  final albums = mode == 'Album Preview';
                  final groups = <String, List<Track>>{};
                  if (albums) {
                    for (final s in pool) {
                      (groups[s.album ?? 'Unknown album'] ??= []).add(s);
                    }
                  } else {
                    for (final p in playlists.playlists) {
                      groups[p.name] = [
                        for (final path in p.trackPaths)
                          if (songs[path] case final song?) song,
                      ];
                    }
                  }
                  final names = groups.keys.toList()..sort();
                  if (names.isEmpty) {
                    _notice(context, 'No collections available.');
                    return;
                  }
                  final key = await showDialog<String>(
                    context: context,
                    builder: (ctx) => SimpleDialog(
                      title: DialogHeading(Text(mode)),
                      children: [
                        for (final name in names)
                          SimpleDialogOption(
                            onPressed: () => Navigator.pop(ctx, name),
                            child: Text(name),
                          ),
                      ],
                    ),
                  );
                  if (key == null || !context.mounted) return;
                  final tracks = groups[key]!;
                  if (albums) {
                    tracks.sort(
                      (a, b) => a.albumDisc == b.albumDisc
                          ? (a.trackNumber ?? 0).compareTo(b.trackNumber ?? 0)
                          : a.albumDisc.compareTo(b.albumDisc),
                    );
                  }
                  play([
                    for (final s in tracks)
                      if (albums)
                        (s, randomClip(s))
                      else
                        for (final e in playable)
                          if (e.$1.path == s.path) e,
                  ]);
                default:
                  if (mode == 'Clip Battle' && playable.length < 2) {
                    _notice(context, 'Save two clips first.');
                    return;
                  }
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          _Game(mode, pool, playable, prefs, player, playlists),
                    ),
                  );
              }
            }

            return CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 18, 18, 7),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: SectionTitle(
                                'Liked Clips',
                                Icons.favorite_rounded,
                                count: clips.length,
                              ),
                            ),
                            IconButton.filledTonal(
                              tooltip: 'Manage clips',
                              onPressed: () => showClips(context),
                              icon: const Icon(Icons.content_cut_rounded),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (playable.isNotEmpty)
                              FilledButton.icon(
                                onPressed: () => play(batch),
                                icon: const Icon(Icons.play_arrow),
                                label: Text(
                                  chosen.isEmpty
                                      ? 'Play all'
                                      : 'Play ${chosen.length}',
                                ),
                              ),
                            if (current != null)
                              ActionChip(
                                mouseCursor: WidgetStateMouseCursor.clickable,
                                avatar: const Icon(
                                  Icons.history_rounded,
                                  size: 18,
                                ),
                                label: const Text('Save last 15s'),
                                onPressed: () => instantClip(context),
                              ),
                            PopupMenuButton<String>(
                              tooltip: 'Discover clips',
                              onSelected: discover,
                              itemBuilder: (_) => [
                                for (final mode in [
                                  'Clip Radio',
                                  'Clip Roulette',
                                  'Daily Mix',
                                  'Smart Highlights',
                                  'Album Preview',
                                  'Playlist Highlights',
                                  'Guess the Song',
                                  'Clip Battle',
                                ])
                                  PopupMenuItem(
                                    enabled: pool.isNotEmpty,
                                    value: mode,
                                    child: Text(mode),
                                  ),
                              ],
                              borderRadius: BorderRadius.circular(16),
                              child: const _MenuLabel(
                                Icons.explore_outlined,
                                'Discover',
                              ),
                            ),
                            PopupMenuButton<String>(
                              onSelected: (v) => setState(() {
                                filter = v;
                                selected.clear();
                              }),
                              itemBuilder: (_) => [
                                for (final f in filters)
                                  PopupMenuItem(
                                    value: f,
                                    child: Text(f.isEmpty ? 'All clips' : f),
                                  ),
                              ],
                              borderRadius: BorderRadius.circular(16),
                              child: _MenuLabel(
                                Icons.filter_list_rounded,
                                active.isEmpty ? 'All clips' : active,
                              ),
                            ),
                            if (batch.isNotEmpty) ...[
                              ActionChip(
                                mouseCursor: WidgetStateMouseCursor.clickable,
                                label: const Text('Smart shuffle'),
                                avatar: const Icon(Icons.shuffle),
                                onPressed: () {
                                  final rng = Random();
                                  final ranked = [
                                    for (final e in batch)
                                      (
                                        e,
                                        -log(1 - rng.nextDouble()) /
                                            (1 +
                                                wins(e.$2) +
                                                (playlists.isLiked(e.$1)
                                                    ? 2
                                                    : 0)),
                                      ),
                                  ];
                                  ranked.sort((a, b) => a.$2.compareTo(b.$2));
                                  play(ranked.map((r) => r.$1).toList());
                                },
                              ),
                              ActionChip(
                                mouseCursor: WidgetStateMouseCursor.clickable,
                                avatar: const Icon(
                                  Icons.multitrack_audio_rounded,
                                  size: 18,
                                ),
                                label: Text(
                                  chosen.isEmpty
                                      ? 'Medley'
                                      : 'Merge ${chosen.length}',
                                ),
                                onPressed: () => _mix(context, prefs, batch),
                              ),
                              if (chosen.isNotEmpty)
                                ActionChip(
                                  mouseCursor: WidgetStateMouseCursor.clickable,
                                  label: const Text('Clear selection'),
                                  onPressed: () => setState(selected.clear),
                                ),
                            ],
                            if (player.currentClip != null)
                              ActionChip(
                                mouseCursor: WidgetStateMouseCursor.clickable,
                                label: const Text('Continue full song'),
                                onPressed: player.continueSong,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                if (clips.isEmpty)
                  const SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: 18),
                    sliver: SliverToBoxAdapter(
                      child: Card(
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 32,
                          ),
                          child: Column(
                            children: [
                              Icon(Icons.content_cut_rounded, size: 32),
                              SizedBox(height: 12),
                              Text(
                                'No saved clips yet. Load a song and tap the scissors to save a clip.',
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
                    sliver: SliverList.builder(
                      itemCount: clips.length,
                      itemBuilder: (context, index) {
                        final clip = clips[index];
                        final song = songs[clip.path];
                        final available =
                            song != null &&
                            song.duration.inMilliseconds >= clip.end;
                        final d = details[clip]!;
                        final indexInSelection = selected.indexOf(clip);
                        void select() => setState(() {
                          if (!selected.remove(clip)) selected.add(clip);
                        });
                        final isCurrent = player.currentClip == clip;
                        final count = wins(clip);
                        final subtitle = [
                          if (d.name.isNotEmpty && song != null) song.title,
                          if (available) song.artist else 'Unavailable',
                          '${_time(clip.start)} – ${_time(clip.end)}',
                          if (d.tags.isNotEmpty) d.tags,
                          if (count > 0)
                            '$count ${count == 1 ? 'win' : 'wins'}',
                        ].where((s) => s.isNotEmpty).join(' · ');
                        return _ClipCard(
                          key: ValueKey(clip),
                          active: isCurrent,
                          available: available,
                          selected: indexInSelection >= 0,
                          child: ListTile(
                            mouseCursor: available
                                ? SystemMouseCursors.click
                                : SystemMouseCursors.basic,
                            selected: indexInSelection >= 0,
                            onLongPress: available ? select : null,
                            enabled: available,
                            leading: _ClipIcon(
                              active: isCurrent,
                              available: available,
                              order: indexInSelection < 0
                                  ? null
                                  : indexInSelection + 1,
                            ),
                            title: HoverText(
                              d.name.isNotEmpty
                                  ? d.name
                                  : song?.title ??
                                        clip.path.split(RegExp(r'[/\\]')).last,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: HoverText(
                              subtitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: PopupMenuButton<String>(
                              enabled: available,
                              onSelected: (v) {
                                switch (v) {
                                  case 'Name, tags & effects':
                                    _details(context, prefs, clip);
                                  case 'Select for merge':
                                    select();
                                  case 'Queue clip':
                                    player.enqueueClip(song!, clip);
                                  case 'Queue full song':
                                    player.enqueue(song!.clone());
                                  case 'Play mix / export':
                                    _mix(context, prefs, [(song!, clip)]);
                                  case 'All sections':
                                    final list =
                                        all
                                            .where(
                                              (c) =>
                                                  c.path == clip.path &&
                                                  c.end <=
                                                      song!
                                                          .duration
                                                          .inMilliseconds,
                                            )
                                            .toList()
                                          ..sort(
                                            (a, b) =>
                                                a.start.compareTo(b.start),
                                          );
                                    showDialog<void>(
                                      context: context,
                                      builder: (ctx) => SimpleDialog(
                                        title: DialogHeading(Text(song!.title)),
                                        children: [
                                          for (final c in list)
                                            SimpleDialogOption(
                                              onPressed: () {
                                                Navigator.pop(ctx);
                                                play([(song, c)]);
                                              },
                                              child: Text(
                                                '${details[c]!.name}  ${_time(c.start)} – ${_time(c.end)}',
                                              ),
                                            ),
                                        ],
                                      ),
                                    );
                                  default:
                                    player.playClips(
                                      [(song!, clip)],
                                      plays: v == 'Loop forever'
                                          ? 0
                                          : int.parse(v.split(' ').last),
                                    );
                                }
                              },
                              itemBuilder: (_) => [
                                for (final v in [
                                  'Name, tags & effects',
                                  'Select for merge',
                                  'All sections',
                                  'Queue clip',
                                  'Queue full song',
                                  'Repeat 2',
                                  'Repeat 3',
                                  'Repeat 5',
                                  'Loop forever',
                                  'Play mix / export',
                                ])
                                  PopupMenuItem(value: v, child: Text(v)),
                              ],
                            ),
                            onTap: available
                                ? selected.isEmpty
                                      ? () => player.playClips([(song, clip)])
                                      : select
                                : null,
                          ),
                        );
                      },
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }
}
