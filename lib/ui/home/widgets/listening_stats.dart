import 'package:tunomize/ui/core/section_reveal.dart';
import 'package:tunomize/ui/core/library_panel.dart';
import 'package:tunomize/ui/core/library_page.dart';
import 'package:tunomize/ui/core/section_title.dart';
import 'package:tunomize/ui/core/overflow_label.dart';
import 'home_tile.dart';
import 'listening_recap.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/data/services/database_service.dart';
import 'package:tunomize/data/services/listening_log.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';

void openStatistics(BuildContext context) => Navigator.push(
  context,
  MaterialPageRoute<void>(builder: (_) => const ListeningStats()),
);

class StatsSummary extends StatelessWidget {
  const StatsSummary(this.songs, {super.key});
  final List<Track> songs;
  @override
  Widget build(BuildContext context) {
    var total = 0, heard = 0;
    for (final song in songs) {
      total += song.playCount;
      if (song.playCount > 0) heard++;
    }
    final colors = Theme.of(context).colorScheme;
    return HomeTile(
      leading: CircleAvatar(
        backgroundColor: colors.primaryContainer,
        foregroundColor: colors.onPrimaryContainer,
        child: const Icon(Icons.bar_chart_rounded),
      ),
      title: 'Listening statistics',
      subtitle: Text('$total plays · $heard of ${songs.length} songs heard'),
      onTap: () => openStatistics(context),
    );
  }
}

String _time(int ms) {
  final d = Duration(milliseconds: ms);
  if (d.inHours > 0) return '${d.inHours}h ${d.inMinutes % 60}m';
  return '${d.inMinutes}m ${d.inSeconds % 60}s';
}

typedef DayTotals = ({int ms, int plays});
Map<String, DayTotals> aggregateDays(
  List<Map<String, Object?>> rows, {
  bool monthly = false,
}) {
  final result = <String, DayTotals>{};
  for (final row in rows) {
    final key = (row['day'] as String).substring(0, monthly ? 7 : 10);
    final prev = result[key];
    result[key] = (
      ms: (prev?.ms ?? 0) + (row['millis'] as int),
      plays: (prev?.plays ?? 0) + (row['plays'] as int),
    );
  }
  return result;
}

class ListeningStats extends StatefulWidget {
  const ListeningStats({super.key});
  @override
  State<ListeningStats> createState() => _ListeningStatsState();
}

class _ListeningStatsState extends State<ListeningStats> {
  late Future<List<Map<String, Object?>>> days = context
      .read<ListeningLog>()
      .days();
  bool monthly = false;
  int group = 0;
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: context.watch<CollectionViewModel>().playCountRevision,
      builder: (context, _, _) => _stats(context),
    );
  }

  Widget _stats(BuildContext context) {
    final theme = Theme.of(context);
    final library = context.watch<CollectionViewModel>().tracks;
    final songs = library.where((t) => t.playCount > 0).toList()
      ..sort((a, b) => b.playCount.compareTo(a.playCount));
    final counts = <String, int>{};
    final names = <String, String>{};
    if (group != 0) {
      for (final t in songs) {
        final tags = group == 1
            ? [t.artist]
            : group == 4
            ? [
                if (t.album?.trim().isNotEmpty == true)
                  '${t.album} · ${t.artist}',
              ]
            : group == 3
            ? t.tags
            : t.genres ?? const <String>[];
        final seen = <String>{};
        for (final tag in tags) {
          final key = tag.trim().toLowerCase();
          if (key.isEmpty || !seen.add(key)) continue;
          names[key] ??= tag.trim();
          counts[key] = (counts[key] ?? 0) + t.playCount;
        }
      }
    }
    final ranked = counts.keys.toList()
      ..sort((a, b) => counts[b]!.compareTo(counts[a]!));
    final total = songs.fold<int>(0, (n, s) => n + s.playCount);
    return LibraryPage(
      icon: Icons.equalizer_rounded,
      title: 'Listening statistics',
      actions: [
        IconButton(
          mouseCursor: SystemMouseCursors.click,
          tooltip: 'Refresh',
          icon: const Icon(Icons.refresh),
          onPressed: () {
            final refreshedDays = context.read<ListeningLog>().days();
            setState(() {
              days = refreshedDays;
            });
          },
        ),
      ],
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: SectionReveal.list(
            padding: const EdgeInsets.all(18),
            children: [
              FutureBuilder(
                future: days,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return const Text(
                      'Could not load listening history. Tap Refresh to retry.',
                    );
                  }
                  if (!snapshot.hasData) return const LinearProgressIndicator();
                  final totals = aggregateDays(
                    snapshot.requireData,
                    monthly: monthly,
                  );
                  final now = DateTime.now();
                  final dates = List.generate(
                    monthly ? 6 : 7,
                    (i) => monthly
                        ? DateTime(now.year, now.month - i)
                        : DateTime(now.year, now.month, now.day - i),
                  );
                  final periods = [
                    for (final date in dates)
                      totals[DatabaseService.dayKey(
                            date,
                          ).substring(0, monthly ? 7 : 10)] ??
                          (ms: 0, plays: 0),
                  ];
                  final ms = periods.fold<int>(0, (n, p) => n + p.ms);
                  final plays = periods.fold<int>(0, (n, p) => n + p.plays);
                  final peak = periods.fold<int>(
                    1,
                    (n, p) => p.ms > n ? p.ms : n,
                  );
                  final local = MaterialLocalizations.of(context);
                  return LibraryPanel(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ExpansionTile(
                            tilePadding: EdgeInsets.zero,
                            title: const SectionTitle(
                              'Recaps and activity',
                              Icons.calendar_month_rounded,
                            ),
                            children: [ListeningRecap(snapshot.requireData)],
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            children: [
                              for (final option in [false, true])
                                ChoiceChip(
                                  mouseCursor: SystemMouseCursors.click,
                                  label: Text(option ? '6 months' : '7 days'),
                                  selected: monthly == option,
                                  onSelected: (_) =>
                                      setState(() => monthly = option),
                                ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            '${_time(ms)} · $plays plays',
                            style: theme.textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 8),
                          for (final (i, p) in periods.indexed)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 5),
                              child: Row(
                                children: [
                                  Expanded(
                                    flex: 3,
                                    child: Text(
                                      monthly
                                          ? local.formatMonthYear(dates[i])
                                          : i == 0
                                          ? 'Today'
                                          : local.formatShortMonthDay(dates[i]),
                                    ),
                                  ),
                                  Expanded(
                                    flex: 4,
                                    child: LinearProgressIndicator(
                                      value: p.ms / peak,
                                      color: i == 0
                                          ? theme.colorScheme.tertiary
                                          : theme.colorScheme.primary,
                                      minHeight: 11,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Text(_time(p.ms)),
                                ],
                              ),
                            ),
                          const SizedBox(height: 8),
                          Text(
                            'Local history starts with this update. Each play counts when a song starts.',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 18),
              LibrarySection(
                'Lifetime in your library',
                Icons.insights_rounded,
                alternate: true,
                children: [
                  const SizedBox(height: 8),
                  Text(
                    '$total plays · ${songs.length} of ${library.length} songs heard',
                  ),
                  if (library.isNotEmpty)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 10),
                        LinearProgressIndicator(
                          value: songs.length / library.length,
                          minHeight: 8,
                          borderRadius: BorderRadius.circular(8),
                          color: theme.colorScheme.tertiary,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${(100 * songs.length / library.length).toStringAsFixed(1)}% of your library',
                        ),
                      ],
                    ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final (i, label) in [
                        'Songs',
                        'Artists',
                        'Genres',
                        'Tags',
                        'Albums',
                      ].indexed)
                        ChoiceChip(
                          mouseCursor: SystemMouseCursors.click,
                          label: Text(label),
                          selected: group == i,
                          onSelected: (_) => setState(() => group = i),
                        ),
                    ],
                  ),
                  if (group == 2 || group == 3)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        group == 3
                            ? 'Each tag on a song receives its plays.'
                            : 'Each genre on a song receives its plays.',
                      ),
                    ),
                  if ((group == 0 ? songs.length : ranked.length) == 0)
                    const Padding(
                      padding: EdgeInsets.all(20),
                      child: Text('No plays to show here yet.'),
                    ),
                  for (
                    int i = 0;
                    i < 10 && i < (group == 0 ? songs.length : ranked.length);
                    i++
                  )
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        radius: 16,
                        backgroundColor: i == 0
                            ? theme.colorScheme.primaryContainer
                            : theme.colorScheme.surfaceContainerHigh,
                        child: Text(
                          '${i + 1}',
                          style: theme.textTheme.labelLarge,
                        ),
                      ),
                      title: OverflowLabel(
                        group == 0 ? songs[i].title : names[ranked[i]]!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: group == 0
                          ? OverflowLabel(
                              songs[i].artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            )
                          : null,
                      trailing: Text(
                        '${group == 0 ? songs[i].playCount : counts[ranked[i]]}',
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
