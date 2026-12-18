import 'package:material_ui/material_ui.dart';
import 'package:file_picker/file_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'dart:io';
import 'package:provider/provider.dart';
import 'package:tunomize/ui/settings/settings_view_model.dart';

// The library scanner uses dart:io paths. Android's external storage picker
// returns a tree URI with a decoded document ID such as "primary:Music".
String musicDirectoryPath(Uri folder) {
  if (folder.scheme == 'file') return folder.toFilePath();
  if (folder.authority == 'com.android.externalstorage.documents' &&
      folder.pathSegments.length == 2 &&
      folder.pathSegments.first == 'tree') {
    final id = folder.pathSegments.last;
    final separator = id.indexOf(':');
    if (separator > 0) {
      final volume = id.substring(0, separator);
      final root = volume == 'primary'
          ? '/storage/emulated/0'
          : '/storage/$volume';
      return '$root/${id.substring(separator + 1)}';
    }
  }
  throw UnsupportedError('The selected folder has no local path.');
}

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Settings'),
          bottom: const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.settings_rounded), text: 'General'),
              Tab(icon: Icon(Icons.palette_rounded), text: 'Appearance'),
              Tab(icon: Icon(Icons.info_rounded), text: 'About'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            const _GeneralSettings(),
            const _AppearanceSettings(),
            const _SettingsPlaceholder(
              icon: Icons.favorite_rounded,
              title: 'Made for music lovers',
              subtitle: 'Thanks for listening with Tunomize.\nVersion 1.0.1',
            ),
          ],
        ),
      ),
    );
  }
}

class _GeneralSettings extends StatelessWidget {
  const _GeneralSettings();

  Future<void> _editLimit(
    BuildContext context,
    int currentLimit,
    String title,
    ValueChanged<int> save, {
    bool days = false,
  }) async {
    var input = currentLimit.toString();
    final limit = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: TextFormField(
          initialValue: input,
          onChanged: (v) => input = v,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: days ? 'Days' : 'Maximum tracks',
            helperText: 'Choose a value from 1 to 500.',
          ),
          onFieldSubmitted: (value) {
            final parsed = int.tryParse(value);
            if (parsed != null && parsed >= 1 && parsed <= 500) {
              Navigator.pop(dialogContext, parsed);
            }
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final parsed = int.tryParse(input);
              if (parsed != null && parsed >= 1 && parsed <= 500) {
                Navigator.pop(dialogContext, parsed);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (limit != null && context.mounted) {
      save(limit);
    }
  }

  Future<void> _editDirectory(
    BuildContext context, {
    String? initialPath,
    int? index,
  }) async {
    final controller = TextEditingController(text: initialPath);
    final path = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          index == null ? 'Add music directory' : 'Edit music directory',
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            labelText: 'Directory path',
            hintText: Platform.isAndroid
                ? '/storage/emulated/0/Music'
                : r'C:\Users\You\Music',
            suffixIcon: IconButton(
              tooltip: 'Browse folders',
              icon: const Icon(Icons.folder_open),
              onPressed: () async {
                try {
                  final folder = await FilePicker.pickDirectory();
                  if (folder != null && dialogContext.mounted) {
                    controller.text = musicDirectoryPath(folder);
                  }
                } catch (_) {
                  if (!dialogContext.mounted || !context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Could not open the folder. Enter its path manually.',
                      ),
                    ),
                  );
                }
              },
            ),
          ),
          onSubmitted: (value) => Navigator.pop(dialogContext, value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (path == null || path.isEmpty || !context.mounted) return;
    if (!await Directory(path).exists()) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('That directory does not exist.')),
        );
      }
      return;
    }
    if (!context.mounted) return;
    final settings = context.read<SettingsViewModel>();
    final directories = settings.musicDirectories.toList();
    final normalized = path
        .replaceAll('\\', '/')
        .replaceAll(RegExp(r'/+$'), '')
        .toLowerCase();
    if (directories.asMap().entries.any(
      (entry) =>
          entry.key != index &&
          entry.value
                  .replaceAll('\\', '/')
                  .replaceAll(RegExp(r'/+$'), '')
                  .toLowerCase() ==
              normalized,
    )) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('That directory is already listed.')),
        );
      }
      return;
    }
    if (index == null) {
      directories.add(path);
    } else {
      directories[index] = path;
    }
    await settings.setMusicDirectories(directories);
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsViewModel>();
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text('System playlists', style: Theme.of(context).textTheme.titleLarge),
        for (final item in <(String, int, IconData, ValueChanged<int>)>[
          (
            'Most Played playlist size',
            settings.mostPlayedLimit,
            Icons.trending_up_rounded,
            settings.setMostPlayedLimit,
          ),
          (
            'Most Recent playlist size',
            settings.recentLimit,
            Icons.history,
            (n) => settings.setRecent(limit: n),
          ),
          (
            'Recently added window',
            settings.recentDays,
            Icons.today,
            (n) => settings.setRecent(days: n),
          ),
        ])
          Card(
            child: ListTile(
              leading: Icon(item.$3),
              title: Text(item.$1),
              subtitle: Text(
                item.$3 == Icons.today
                    ? 'Last ${item.$2} days'
                    : 'Show up to ${item.$2} tracks.',
              ),
              trailing: const Icon(Icons.edit_outlined),
              onTap: () => _editLimit(
                context,
                item.$2,
                item.$1,
                item.$4,
                days: item.$3 == Icons.today,
              ),
            ),
          ),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.folder_open_rounded),
                title: const Text('Music directories'),
                subtitle: const Text(
                  'Tunomize searches these folders for MP3 files.',
                ),
                trailing: IconButton(
                  tooltip: 'Add directory',
                  icon: const Icon(Icons.add),
                  onPressed: () => _editDirectory(context),
                ),
              ),
              if (Platform.isAndroid)
                ValueListenableBuilder<bool>(
                  valueListenable: settings.audioAccessDenied,
                  builder: (context, denied, _) => Column(
                    children: [
                      if (denied)
                        ListTile(
                          title: const Text(
                            'Allow Music and audio in app permissions, then rescan.',
                          ),
                          trailing: const Icon(Icons.settings),
                          onTap: openAppSettings,
                        ),
                      TextButton.icon(
                        onPressed: settings.rescan,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Rescan folders'),
                      ),
                    ],
                  ),
                ),
              if (settings.musicDirectories.isEmpty)
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Text('No music directories added.'),
                ),
              ...settings.musicDirectories.asMap().entries.map(
                (entry) => ListTile(
                  leading: const SizedBox(width: 24),
                  title: Text(
                    entry.value,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Edit directory',
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () => _editDirectory(
                          context,
                          initialPath: entry.value,
                          index: entry.key,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Delete directory',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () {
                          final directories = settings.musicDirectories.toList()
                            ..removeAt(entry.key);
                          settings.setMusicDirectories(directories);
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AppearanceSettings extends StatelessWidget {
  const _AppearanceSettings();

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsViewModel>();
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Card(
          child: SwitchListTile.adaptive(
            secondary: Icon(
              settings.isDarkTheme
                  ? Icons.dark_mode_rounded
                  : Icons.light_mode_rounded,
            ),
            title: const Text('Dark theme'),
            subtitle: const Text('Use a darker look throughout Tunomize.'),
            value: settings.isDarkTheme,
            onChanged: settings.setDarkTheme,
          ),
        ),
      ],
    );
  }
}

class _SettingsPlaceholder extends StatelessWidget {
  const _SettingsPlaceholder({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                gradient: LinearGradient(
                  colors: [colors.primaryContainer, colors.tertiaryContainer],
                ),
              ),
              child: Icon(icon, size: 38, color: colors.primary),
            ),
            const SizedBox(height: 18),
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(subtitle, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}
