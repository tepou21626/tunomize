import 'package:tunomize/ui/core/section_reveal.dart';
import 'package:tunomize/ui/core/library_page.dart';
import 'dart:async';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:tunomize/data/services/options.dart';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/data/repositories/tracks_repository.dart';
import 'package:tunomize/data/repositories/playlists_repository.dart';
import 'package:tunomize/data/services/database_service.dart';
import 'package:tunomize/data/services/library_backup.dart';
import 'package:tunomize/data/services/listening_log.dart';
import 'package:tunomize/domain/models/playlist.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/settings/settings_view_model.dart';

Future<Uint8List> _encode(
  List<Track> tracks,
  List<Playlist> lists,
  List<Map<String, Object?>> days,
  Map<String, Object> prefs,
) => Isolate.run(() => encodeLibrary(tracks, lists, days, prefs));
Future<RestorePlan> _read(
  Uint8List bytes,
  List<Track> tracks,
  List<Playlist> lists,
) => Isolate.run(() => RestorePlan.read(bytes, tracks, lists));

Future<File> automaticFile() async =>
    File('${(await getApplicationSupportDirectory()).path}/tunomize-auto.json');

class BackupSchedule {
  BackupSchedule(BuildContext context)
    : tracks = context.read<TracksRepository>(),
      lists = context.read<PlaylistsRepository>(),
      log = context.read<ListeningLog>(),
      settings = context.read<SettingsViewModel>() {
    options.addListener(check);
    timer = Timer.periodic(const Duration(minutes: 30), (_) => check());
    check();
  }
  final TracksRepository tracks;
  final PlaylistsRepository lists;
  final ListeningLog log;
  final SettingsViewModel settings;
  late final Timer timer;
  bool busy = false;
  final status = ValueNotifier<String>('No automatic backup yet');
  void dispose() {
    timer.cancel();
    options.removeListener(check);
  }

  Future<void> check() async {
    if (busy || !Option.backups.enabled) return;
    busy = true;
    try {
      final dest = await automaticFile();
      if (await dest.exists()) {
        final date = await dest.lastModified();
        status.value =
            'Last backup: ${date.toLocal().toString().split(".").first}';
        if (DateTime.now().difference(date) <
            Duration(days: Option.backups.value == 1 ? 1 : 7)) {
          return;
        }
      }
      await Future.wait([
        tracks.initialized,
        lists.initialized,
        settings.ready,
      ]);
      if (tracks.audioAccessDenied.value || tracks.tracks.isEmpty) {
        status.value = 'Waiting for music library';
        return;
      }
      final bytes = await _encode(
        tracks.tracks,
        lists.playlists,
        await log.days(),
        {
          ...settings.backupPreferences(),
          'events': [
            for (final e in await log.database.playEvents())
              [e['id'], e['path'], e['day']],
          ],
        },
      );
      if (!Option.backups.enabled) return;
      final staged = File('${dest.path}.tmp');
      await staged.writeAsBytes(bytes, flush: true);
      await staged.rename(dest.path);
      status.value =
          'Last backup: ${DateTime.now().toString().split(".").first}';
    } catch (e) {
      status.value = 'Backup failed. Will retry automatically.';
      debugPrint('Auto backup: $e');
    } finally {
      busy = false;
    }
  }
}

class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key});
  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  bool working = false;
  String? message;
  Future<void> run(bool restore, {bool automatic = false}) async {
    if (working) return;
    final tracks = context.read<TracksRepository>();
    final lists = context.read<PlaylistsRepository>();
    final settings = context.read<SettingsViewModel>();
    final log = context.read<ListeningLog>();
    final db = context.read<DatabaseService>();
    setState(() {
      working = true;
      message = null;
    });
    bool committed = false;
    try {
      await Future.wait([
        tracks.initialized,
        lists.initialized,
        settings.ready,
      ]);
      if (!restore) {
        final days = await log.days();
        final bytes = await _encode(tracks.tracks, lists.playlists, days, {
          ...settings.backupPreferences(),
          'events': [
            for (final e in await db.playEvents())
              [e['id'], e['path'], e['day']],
          ],
        });
        final uri = await FilePicker.saveFile(
          fileName: 'Tunomize-${DatabaseService.dayKey(DateTime.now())}.json',
          bytes: bytes,
          mimeType: 'application/json',
          dialogTitle: 'Save library backup',
        );
        if (uri != null) message = 'Backup saved.';
        return;
      }
      final buffer = BytesBuilder(copy: false);
      if (automatic) {
        final backup = await automaticFile();
        if (!await backup.exists()) {
          message = 'No automatic backup yet.';
          return;
        }
        if (await backup.length() > backupLimit) throw const FormatException();
        buffer.add(await backup.readAsBytes());
      } else {
        final file = await FilePicker.pickFile(
          dialogTitle: 'Choose a Tunomize backup',
          type: FileType.custom,
          allowedExtensions: ['json'],
        );
        if (file == null) return;

        await for (final chunk in file.readAsByteStream()) {
          if (buffer.length + chunk.length > backupLimit) {
            throw const FormatException('Backup exceeds 64 MB.');
          }
          buffer.add(chunk);
        }
      }
      final plan = await _read(
        buffer.takeBytes(),
        tracks.tracks,
        lists.playlists,
      );
      SettingsViewModel.validatePreferences(plan.settings);
      if (!mounted) return;
      var prefs = true;
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => StatefulBuilder(
          builder: (c, update) => AlertDialog(
            title: const Text('Review restore'),
            scrollable: true,
            content: SizedBox(
              width: 400,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Backup from ${MaterialLocalizations.of(c).formatMediumDate(plan.created)}',
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '${plan.counts.length} songs matched · ${plan.relocated} moved\n${plan.lists.length} playlists to add · ${plan.renamed} renamed\n${plan.likes.length} liked songs · ${plan.days.length} days of history',
                  ),
                  if (plan.missing.isNotEmpty)
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: Text(
                        '${plan.missing.length} unmatched songs will be skipped',
                      ),
                      children: [
                        for (final path in plan.missing.take(20))
                          ListTile(title: Text(path)),
                        if (plan.missing.length > 20)
                          const Text('Showing the first 20 paths.'),
                      ],
                    ),
                  const SizedBox(height: 12),
                  const Text(
                    'Existing playlists stay intact. Likes are combined. Play counts and daily totals keep the higher value.',
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Replace appearance, home and playback preferences',
                    ),
                    value: prefs,
                    onChanged: (v) => update(() => prefs = v!),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Restore'),
              ),
            ],
          ),
        ),
      );
      if (ok != true || !mounted) return;
      await log.flush();
      await plan.merge(db);
      committed = true;
      tracks.mergePlayCounts(plan.counts);
      await lists.initialize();
      if (prefs) await settings.restorePreferences(plan.settings);
      await lists.refreshMostPlayed();
      message =
          'Restore complete. Added ${plan.lists.length} playlists. Skipped ${plan.missing.length} unmatched songs.';
    } on FormatException catch (e) {
      message = e.message;
    } catch (e) {
      debugPrint('Backup operation failed: $e');
      message = committed
          ? 'Library data was imported, but settings or refresh failed. Restart Tunomize to reload.'
          : restore
          ? 'Could not restore this backup. No library data was imported.'
          : 'Could not save backup. Check storage space and permissions.';
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !working,
    child: LibraryPage(
      icon: Icons.settings_backup_restore_rounded,
      automaticallyImplyLeading: !working,
      title: 'Backup and restore',
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: SectionReveal.list(
            padding: const EdgeInsets.all(20),
            children: [
              LibrarySection(
                'Save a copy',
                Icons.file_download_outlined,
                alternate: false,
                children: [
                  const SizedBox(height: 8),
                  const Text(
                    'Includes playlists and their covers, smart rules, likes, library play counts, listening history, theme, Home layout, crossfade and playlist limits. The JSON contains file paths. Store it somewhere private.',
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    icon: const Icon(Icons.file_download_outlined),
                    label: const Text('Save backup'),
                    onPressed: working ? null : () => run(false),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              LibrarySection(
                'Restore library data',
                Icons.restore,
                alternate: true,
                children: [
                  const SizedBox(height: 8),
                  const Text(
                    'Copy your MP3 files separately and scan the music folders first. Songs match by path or by a unique filename and duration. Restoring never changes MP3 files, folder access or the current queue.',
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.restore),
                    label: const Text('Choose backup'),
                    onPressed: working ? null : () => run(true),
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.history),
                    label: const Text('Restore latest automatic backup'),
                    onPressed: working
                        ? null
                        : () => run(true, automatic: true),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (working) const LinearProgressIndicator(),
              if (message != null)
                Semantics(liveRegion: true, child: Text(message!)),
            ],
          ),
        ),
      ),
    ),
  );
}
