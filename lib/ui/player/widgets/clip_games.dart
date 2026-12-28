part of 'clips_dialog.dart';

class _Game extends StatefulWidget {
  const _Game(
    this.mode,
    this.songs,
    this.clips,
    this.prefs,
    this.player,
    this.likes,
  );
  final String mode;
  final List<Track> songs;
  final List<_Entry> clips;
  final SharedPreferences prefs;
  final PlaybackRepository player;
  final PlaylistsRepository likes;
  @override
  State<_Game> createState() => _GameState();
}

class _GameState extends State<_Game> {
  final rng = Random();
  late List<_Entry> round;
  late List<Track> answers;
  int score = 0, attempts = 0, index = 0;
  bool revealed = false;
  bool get battle => widget.mode == 'Clip Battle';
  bool get quiz => widget.mode == 'Guess the Song';
  _Entry get current => round[index];
  Future<List<Lyric>>? lyrics;
  Future<List<Lyric>> load(String path) async {
    try {
      return (await LyricsFile.read(
        (await LyricsFile(path).target()).openRead(),
      )).lines;
    } catch (_) {
      return [];
    }
  }

  @override
  void initState() {
    super.initState();
    next();
  }

  @override
  void dispose() {
    if (widget.player.currentClip == current.$2) widget.player.pause();
    super.dispose();
  }

  void next() {
    index = 0;
    revealed = false;
    if (battle) {
      round = (widget.clips.toList()..shuffle(rng)).take(2).toList();
    } else {
      final picks = widget.songs.toList()..shuffle(rng);
      final song = picks.first;
      final c = randomClip(song, random: rng);
      round = [
        (
          song,
          quiz
              ? (path: c.path, start: c.start, end: min(c.end, c.start + 5000))
              : c,
        ),
      ];
      answers = picks.take(4).toList()..shuffle(rng);
      if (!quiz) lyrics = load(song.path);
    }
    widget.player.playClips([current]);
  }

  void advance() => setState(next);
  @override
  Widget build(BuildContext context) {
    final (song, clip) = current;
    final player = widget.player;
    return Scaffold(
      appBar: AppBar(title: Text(widget.mode)),
      body: SafeArea(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragEnd: battle || quiz
              ? null
              : (event) {
                  if ((event.primaryVelocity ?? 0).abs() > 150) advance();
                },
          child: Center(
            child: SingleChildScrollView(
              physics: battle || quiz || MediaQuery.sizeOf(context).height < 480
                  ? null
                  : const NeverScrollableScrollPhysics(),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (quiz) Text('Score $score / $attempts'),
                      if (!quiz || revealed) ...[
                        SizedBox.square(
                          dimension: min(
                            320,
                            MediaQuery.sizeOf(context).height * .31,
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(24),
                            child: ValueListenableBuilder(
                              valueListenable: player.currentAlbumCover,
                              builder: (_, data, _) => data == null
                                  ? const Icon(Icons.music_note, size: 92)
                                  : Image.memory(
                                      data,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) => const Icon(
                                        Icons.music_note,
                                        size: 92,
                                      ),
                                    ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          song.title,
                          style: Theme.of(context).textTheme.headlineSmall,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                        ),
                        Text(song.artist),
                      ] else
                        const Icon(Icons.graphic_eq, size: 96),
                      if (!battle && !quiz)
                        FutureBuilder(
                          future: lyrics,
                          builder: (_, snapshot) => ValueListenableBuilder(
                            valueListenable: player.activeTrackPosition,
                            builder: (_, position, _) {
                              final lines = snapshot.data ?? [];
                              final i = lyricIndex(lines, position);
                              return Padding(
                                padding: const EdgeInsets.all(16),
                                child: Text(
                                  i < 0
                                      ? 'Swipe up for another moment'
                                      : lines[i].text,
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                ),
                              );
                            },
                          ),
                        ),
                      if (quiz)
                        for (final answer in answers)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: SizedBox(
                              width: double.infinity,
                              child: OutlinedButton(
                                onPressed: revealed
                                    ? null
                                    : () => setState(() {
                                        revealed = true;
                                        attempts++;
                                        if (answer.path == song.path) score++;
                                      }),
                                child: Text(
                                  '${answer.title} · ${answer.artist}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ),
                      if (battle)
                        for (int i = 0; i < 2; i++)
                          _ClipCard(
                            active: index == i,
                            available: true,
                            child: ListTile(
                              mouseCursor: SystemMouseCursors.click,
                              selected: index == i,
                              title: Text(
                                '${i == 0 ? 'A' : 'B'} · ${round[i].$1.title}',
                              ),
                              subtitle: Text(_time(round[i].$2.start)),
                              leading: _ClipIcon(
                                active: index == i,
                                available: true,
                              ),
                              onTap: () {
                                setState(() => index = i);
                                player.playClips([current]);
                              },
                              trailing: TextButton(
                                onPressed: () async {
                                  final key = 'wins.${_id(round[i].$2)}';
                                  await widget.prefs.setInt(
                                    key,
                                    (widget.prefs.getInt(key) ?? 0) + 1,
                                  );
                                  _clipRevision.value++;
                                  if (mounted) advance();
                                },
                                child: const Text('Vote'),
                              ),
                            ),
                          ),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 8,
                        children: [
                          IconButton(
                            tooltip: 'Replay',
                            onPressed: () => player.playClips([current]),
                            icon: const Icon(Icons.replay),
                          ),
                          if (!battle && !quiz) ...[
                            IconButton(
                              tooltip: 'Save clip',
                              onPressed: () => _saveClip(context, clip),
                              icon: const Icon(Icons.content_cut),
                            ),
                            IconButton(
                              tooltip: 'Like song',
                              onPressed: () async {
                                await widget.likes.toggleLiked(song);
                                if (mounted) setState(() {});
                              },
                              icon: Icon(
                                widget.likes.isLiked(song)
                                    ? Icons.favorite
                                    : Icons.favorite_border,
                              ),
                            ),
                            TextButton(
                              onPressed: () {
                                player.continueSong();
                                Navigator.pop(context);
                              },
                              child: const Text('Full song'),
                            ),
                          ],
                          FilledButton(
                            onPressed: advance,
                            child: const Text('Next'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
