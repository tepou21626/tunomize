import 'package:tunomize/ui/core/section_reveal.dart';
import 'package:tunomize/ui/core/library_panel.dart';
import 'package:tunomize/ui/core/library_page.dart';
import 'maintenance_screen.dart';
import 'dart:io';
import 'package:tunomize/data/services/file_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/data/services/lyrics_file.dart';
import 'package:tunomize/domain/library_health.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'package:tunomize/ui/core/edit_track_dialog_widget.dart';
import 'batch_editor.dart';

class LibraryHealthScreen extends StatefulWidget {
  const LibraryHealthScreen({super.key});
  @override
  State<LibraryHealthScreen> createState() => _LibraryHealthState();
}

class _LibraryHealthState extends State<LibraryHealthScreen> {
  late final library = context.read<CollectionViewModel>();
  late Findings findings = inspectLibrary(library.tracks);
  int? checked;
  bool scanning = false;
  bool stopping = false;

  Future<void> check(Track song, Findings result) async {
    void flag(HealthIssue issue) => (result[issue] ??= []).add(song);
    try {
      if (!await File(song.path).exists()) {
        flag(HealthIssue.unavailable);
        return;
      }
      try {
        if (song.path.toLowerCase().endsWith('.mp3') &&
            await FileService().missingNameTags(song.path)) {
          flag(HealthIssue.embedded);
        }
      } catch (_) {
        flag(HealthIssue.error);
      }
      if (!await (await LyricsFile(song.path).target()).exists()) {
        flag(HealthIssue.lyrics);
      }
      if (!mounted) return;
      if ((await library.loadEditorArtwork(song))?.isNotEmpty != true) {
        flag(HealthIssue.artwork);
      }
    } catch (_) {
      if (result[HealthIssue.error]?.lastOrNull != song) {
        flag(HealthIssue.error);
      }
    }
  }

  Future<void> scan() async {
    final songs = library.tracks.toList();
    setState(() {
      scanning = true;
      stopping = false;
      checked = 0;
      findings = inspectLibrary(songs);
    });
    for (final song in songs) {
      if (!mounted || stopping) break;
      await check(song, findings);
      if (!mounted) return;
      checked = checked! + 1;
      if (checked! % 10 == 0) setState(() {});
    }
    if (mounted) setState(() => scanning = false);
  }

  Future<void> review(HealthIssue issue) async {
    final edited = await Navigator.push<Track>(
      context,
      MaterialPageRoute(
        builder: (_) => _Review(issue, findings[issue]!.toList()),
      ),
    );
    if (!mounted) return;
    final updated = inspectLibrary(library.tracks);
    if (checked != null) {
      for (final issue in HealthIssue.values.skip(
        HealthIssue.unavailable.index,
      )) {
        updated[issue] = [...?findings[issue]]..remove(edited);
      }
      if (edited != null && library.tracks.contains(edited)) {
        await check(edited, updated);
      }
    }
    if (mounted) setState(() => findings = updated);
  }

  @override
  Widget build(BuildContext context) {
    final total = library.tracks.length;
    final count = findings.values
        .expand((list) => list)
        .map((t) => t.path)
        .toSet()
        .length;
    Widget row(HealthIssue issue) {
      final n = findings[issue]?.length ?? 0;
      return ListTile(
        enabled: !scanning && n > 0,
        onTap: () => review(issue),
        title: Text(issue.label),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('$n'),
            const SizedBox(width: 8),
            Icon(n == 0 ? Icons.check_circle_outline : Icons.chevron_right),
          ],
        ),
      );
    }

    return LibraryPage(
      icon: Icons.health_and_safety_outlined,
      title: 'Library health',
      actions: [
        IconButton(
          tooltip: 'Library maintenance',
          icon: const Icon(Icons.build_outlined),
          onPressed: scanning
              ? null
              : () async {
                  await Navigator.push<void>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const MaintenanceScreen(),
                    ),
                  );
                  if (mounted) {
                    setState(() {
                      checked = null;
                      findings = inspectLibrary(library.tracks);
                    });
                  }
                },
        ),
      ],
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: SectionReveal.list(
              padding: const EdgeInsets.all(16),
              children: [
                LibrarySection(
                  '$count of $total songs to review',
                  Icons.fact_check_outlined,
                  children: [
                    const SizedBox(height: 12),
                    LinearProgressIndicator(
                      value: total == 0 ? 0 : count / total,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Checks use library details, including names inferred from filenames. A song can appear in several groups.',
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                LibraryPanel(
                  child: Column(
                    children: [
                      for (final issue in HealthIssue.values.take(
                        HealthIssue.unavailable.index,
                      ))
                        row(issue),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                LibrarySection(
                  'File checks',
                  Icons.folder_open_rounded,
                  alternate: true,
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      subtitle: Text(
                        checked == null
                            ? 'Check availability, embedded names, artwork and synced lyrics on this device.'
                            : 'Checked $checked of $total files',
                      ),
                      trailing: FilledButton(
                        onPressed: total == 0
                            ? null
                            : scanning
                            ? () => setState(() => stopping = true)
                            : scan,
                        child: Text(scanning ? 'Stop' : 'Scan'),
                      ),
                    ),
                    if (scanning)
                      LinearProgressIndicator(value: checked! / total),
                    if (checked != null)
                      for (final issue in HealthIssue.values.skip(
                        HealthIssue.unavailable.index,
                      ))
                        row(issue),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Review extends StatelessWidget {
  const _Review(this.issue, this.songs);
  final HealthIssue issue;
  final List<Track> songs;
  @override
  Widget build(BuildContext context) {
    final unavailable = issue == HealthIssue.unavailable;
    return LibraryPage(
      icon: Icons.fact_check_outlined,
      title: issue.label,
      actions: [
        if ([
          HealthIssue.album,
          HealthIssue.artist,
          HealthIssue.variants,
          HealthIssue.year,
          HealthIssue.genre,
        ].contains(issue))
          IconButton(
            tooltip: 'Batch edit matches',
            icon: const Icon(Icons.edit_note),
            onPressed: () async {
              await Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      BatchEditor(paths: songs.map((t) => t.path).toSet()),
                ),
              );
              if (context.mounted) Navigator.pop(context);
            },
          ),
      ],
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: LibraryPanel(
          child: ListView.builder(
            itemCount: songs.length,
            itemBuilder: (context, i) {
              final song = songs[i];
              return ListTile(
                title: Text(song.title),
                subtitle: Text(
                  [
                    [
                      song.artist,
                      ?song.album,
                      if (song.trackNumber != null) '#${song.trackNumber}',
                    ].join(' · '),
                    song.path,
                    if (issue == HealthIssue.swapped)
                      'Suggested swap: ${suggestedSwap(song)?.label}',
                    if (unavailable)
                      'Check storage access or restore the file at this path.',
                    if (issue == HealthIssue.lyrics)
                      'Add a matching .lrc file or open lyrics in the player.',
                  ].join('\n'),
                ),
                trailing: unavailable ? null : const Icon(Icons.edit_outlined),
                onTap: unavailable
                    ? null
                    : () async {
                        final saved = await showDialog<bool>(
                          context: context,
                          builder: (_) => EditTrackDialogWidget(
                            track: song,
                            writeLibraryDetails: issue == HealthIssue.embedded,
                          ),
                        );
                        if (context.mounted &&
                            (saved == true ||
                                !context
                                    .read<CollectionViewModel>()
                                    .tracks
                                    .contains(song))) {
                          Navigator.pop(context, song);
                        }
                      },
              );
            },
          ),
        ),
      ),
    );
  }
}
