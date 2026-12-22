import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/data/repositories/tracks_repository.dart';
import 'duplicates.dart';
import 'batch_editor.dart';
import 'backup_screen.dart';
import 'device_transfer_screen.dart';

class LibraryTools extends StatelessWidget {
  const LibraryTools({super.key});
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget tool(IconData icon, String title, String description, Widget page) =>
        Card(
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 10,
            ),
            leading: CircleAvatar(
              backgroundColor: theme.colorScheme.primaryContainer,
              foregroundColor: theme.colorScheme.onPrimaryContainer,
              child: Icon(icon),
            ),
            title: Text(title, style: theme.textTheme.titleMedium),
            subtitle: Text(description),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              await context.read<TracksRepository>().initialized;
              if (context.mounted) {
                Navigator.push(
                  context,
                  MaterialPageRoute<void>(builder: (_) => page),
                );
              }
            },
          ),
        );
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('Library tools', style: theme.textTheme.headlineSmall),
            const SizedBox(height: 14),
            tool(
              Icons.devices,
              'Device transfer',
              'Send or receive MP3s over HTTPS on your local network.',
              const DeviceTransferScreen(),
            ),
            tool(
              Icons.content_copy_rounded,
              'Duplicate finder',
              'Compare identical files and songs with matching titles and artists.',
              const Duplicates(),
            ),
            tool(
              Icons.edit_note_rounded,
              'Batch editor',
              'Change the artist, album, year or genres, or add tags to several songs.',
              const BatchEditor(),
            ),
            tool(
              Icons.settings_backup_restore_rounded,
              'Backup and restore',
              'Transfer playlists, likes, listening history and preferences.',
              const BackupScreen(),
            ),
          ],
        ),
      ),
    );
  }
}
