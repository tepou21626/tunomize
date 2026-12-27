import 'package:tunomize/ui/core/section_reveal.dart';
import 'package:tunomize/ui/core/library_page.dart';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:provider/provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tunomize/data/services/library_maintenance.dart';
import 'package:tunomize/data/services/database_service.dart';
import 'package:tunomize/data/repositories/playlists_repository.dart';
import 'package:tunomize/data/repositories/tracks_repository.dart';
import 'package:tunomize/ui/settings/widgets/settings_screen.dart';

class MaintenanceScreen extends StatefulWidget {
  const MaintenanceScreen({super.key});
  @override
  State<MaintenanceScreen> createState() => _MaintenanceState();
}

class _MaintenanceState extends State<MaintenanceScreen> {
  late final service = context.read<DatabaseService>();
  late final library = context.read<TracksRepository>();
  final pattern = TextEditingController(
    text: '{artist}/{album}/{track} - {title}',
  );
  bool busy = true;
  String status = '', summary = '';
  List<Relink> links = [];
  @override
  void initState() {
    super.initState();
    run(load);
  }

  @override
  void dispose() {
    pattern.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() task) async {
    setState(() {
      busy = true;
      status = '';
    });
    try {
      await task();
    } catch (_) {
      status =
          'Could not finish. Check folder permissions and refresh the library.';
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> load() async {
    final db = await service.database;
    final timer = Stopwatch()..start();
    links = await movedSongs(db, library.tracks);
    final art =
        (await db.rawQuery(
              'SELECT SUM(length(image)) AS bytes FROM trackArtwork',
            )).single['bytes']
            as int? ??
        0;
    final size = await File(db.path).length();
    summary =
        '${library.tracks.length} songs · ${(size / 1048576).toStringAsFixed(1)} MB database · ${(art / 1048576).toStringAsFixed(1)} MB track artwork · ${timer.elapsedMilliseconds} ms recovery scan';
  }

  Future<void> relink(Relink link) async {
    final lists = context.read<PlaylistsRepository>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Relink this recording?'),
        scrollable: true,
        content: Text(
          'Missing file\n${link.oldPath}\n\nCurrent file\n${link.path}\n\nThe filename and duration match. Confirm these are the same recording. This combines play counts, tags and playlist entries and removes the old library record. It cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Relink'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await relinkSong(await service.database, link);
    await library.refreshMusicDirectories();
    await lists.initialize();
    await load();
    status = 'Relinked recording.';
  }

  Future<void> export() async {
    final tracks = library.tracks.toList();
    final layout = pattern.text;
    final uri = await FilePicker.pickDirectory();
    if (uri == null || !mounted) return;
    final parent = Directory(musicDirectoryPath(uri));
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Copy ${tracks.length} songs?'),
        scrollable: true,
        content: Text(
          'A new folder will be created in ${parent.path}. Choose a location outside the scanned library to avoid duplicates. Originals stay in place. Files with duplicate destinations are skipped.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Copy songs'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final n = await exportOrganized(parent, tracks, layout);
    status =
        'Copied $n of ${tracks.length} songs. Skipped ${tracks.length - n} duplicate or inaccessible destinations.';
  }

  @override
  Widget build(BuildContext context) => LibraryPage(
    icon: Icons.build_outlined,
    title: 'Library maintenance',
    body: SafeArea(
      child: SectionReveal.list(
        padding: const EdgeInsets.all(18),
        children: [
          if (busy) const LinearProgressIndicator(),
          if (status.isNotEmpty) Text(status),
          LibrarySection(
            'Diagnostics',
            Icons.monitor_heart_outlined,
            alternate: false,
            children: [Text(summary)],
          ),
          const SizedBox(height: 16),
          LibrarySection(
            'Moved songs',
            Icons.link,
            alternate: true,
            children: [
              if (!busy && links.isEmpty)
                const Text(
                  'No missing recordings with a unique filename and duration match.',
                ),
              for (final link in links)
                ListTile(
                  title: Text(link.oldPath),
                  subtitle: Text(link.path),
                  trailing: const Icon(Icons.link),
                  onTap: busy ? null : () => run(() => relink(link)),
                ),
            ],
          ),
          const SizedBox(height: 16),
          LibrarySection(
            'Organize copies',
            Icons.folder_copy_outlined,
            alternate: false,
            children: [
              const Text(
                'Use / for folders and {artist}, {album}, {year}, {track} or {title} for names.',
              ),
              TextField(
                enabled: !busy,
                controller: pattern,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Folder and filename pattern',
                ),
              ),
              for (final t in library.tracks.take(3))
                ListTile(
                  leading: const Icon(Icons.music_note),
                  title: Text(organizedName(t, pattern.text)),
                ),
              FilledButton(
                onPressed:
                    busy ||
                        pattern.text.trim().isEmpty ||
                        library.tracks.isEmpty
                    ? null
                    : () => run(export),
                child: const Text('Choose copy destination'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
