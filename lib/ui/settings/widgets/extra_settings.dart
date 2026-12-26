import 'package:tunomize/ui/core/section_title.dart';
import 'package:tunomize/data/services/bluetooth_volume.dart';
import 'package:tunomize/data/services/preview_cache.dart';
import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tunomize/data/repositories/albums_repository.dart';
import 'package:tunomize/data/repositories/artists_repository.dart';
import 'package:tunomize/data/repositories/playback_repository.dart';
import 'package:tunomize/data/repositories/playlists_repository.dart';
import 'package:tunomize/data/repositories/tracks_repository.dart';
import 'package:tunomize/data/services/database_service.dart';
import 'package:tunomize/data/services/equalizer.dart';
import 'package:tunomize/data/services/listening_log.dart';
import 'package:tunomize/data/services/lrclib.dart';
import 'package:tunomize/data/services/options.dart';
import 'package:tunomize/data/services/storage_service.dart';
import 'package:tunomize/ui/library_tools/backup_screen.dart';
import 'package:tunomize/ui/playlists/playlist_view_model.dart';
import '../settings_view_model.dart';

String cacheSizeLabel(int bytes) {
  const units = ['B', 'KB', 'MB', 'GB', 'TB', 'PB', 'EB'];
  var value = bytes.toDouble();
  var i = 0;
  while (value >= 1024 && i < units.length - 1) {
    value /= 1024;
    i++;
  }
  return '${value.toStringAsFixed(i == 0 || value >= 999.95 ? 0 : 1)} ${units[i]}';
}

const channel = SettingsViewModel.channel;

Widget choice(Option option, String title, List<String> labels) => Builder(
  builder: (context) {
    final colors = Theme.of(context).colorScheme;
    final selected = option.value;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 4,
          children: [
            Text(title, style: Theme.of(context).textTheme.bodyLarge),
            MenuAnchor(
              alignmentOffset: const Offset(0, 4),
              style: MenuStyle(
                padding: const WidgetStatePropertyAll(EdgeInsets.all(6)),
                shape: WidgetStatePropertyAll(
                  RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
              ),
              menuChildren: [
                for (final (index, label) in labels.indexed)
                  MenuItemButton(
                    style: MenuItemButton.styleFrom(
                      minimumSize: const Size(152, 48),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      backgroundColor: index == selected
                          ? colors.secondaryContainer
                          : null,
                      foregroundColor: index == selected
                          ? colors.onSecondaryContainer
                          : null,
                    ),
                    leadingIcon: Icon(
                      index == selected ? Icons.check_rounded : null,
                      size: 20,
                    ),
                    onPressed: () {
                      if (index != selected) option.set(index);
                    },
                    child: Semantics(
                      selected: index == selected,
                      child: Text(label),
                    ),
                  ),
              ],
              builder: (context, controller, _) => Semantics(
                label: title,
                expanded: controller.isOpen,
                child: FilledButton.tonal(
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      18,
                      10,
                      12,
                      10,
                    ),
                    minimumSize: const Size(112, 42),
                    shape: const StadiumBorder(),
                  ),
                  onPressed: () => controller.isOpen
                      ? controller.close()
                      : controller.open(),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(child: Text(labels[selected])),
                      const SizedBox(width: 8),
                      Icon(
                        controller.isOpen
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        size: 20,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  },
);

class SettingSlider extends StatelessWidget {
  const SettingSlider(
    this.title, {
    super.key,
    required this.value,
    required this.max,
    required this.onChanged,
    this.min = 0,
    this.unit = '',
  });
  final String title, unit;
  final int min, max, value;
  final ValueChanged<int> onChanged;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final display = '$value$unit';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: Text(title, style: theme.textTheme.bodyLarge)),
              const SizedBox(width: 8),
              DecoratedBox(
                decoration: ShapeDecoration(
                  shape: const StadiumBorder(),
                  color: colors.primaryContainer,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 5,
                  ),
                  child: Text(
                    display,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: colors.onPrimaryContainer,
                    ),
                  ),
                ),
              ),
            ],
          ),
          Semantics(
            label: title,
            child: Slider(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
              min: min.toDouble(),
              max: max.toDouble(),
              divisions: max - min,
              value: value.toDouble(),
              label: display,
              onChanged: (v) => onChanged(v.round()),
            ),
          ),
        ],
      ),
    );
  }
}

class PlayerAppearance extends StatelessWidget {
  const PlayerAppearance({super.key});
  @override
  Widget build(BuildContext context) {
    context.watch<SettingsViewModel>();
    Widget slider(Option o, String title, String unit) => SettingSlider(
      title,
      unit: unit,
      value: o.value,
      max: o.max,
      onChanged: o.set,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('Now playing', Icons.album_rounded),
        const SizedBox(height: 8),
        Card(
          child: Column(
            children: [
              slider(Option.intensity, 'Artwork background intensity', '%'),
              slider(Option.blur, 'Background blur', ''),
              choice(Option.motion, 'Animation speed', [
                'Off',
                'Reduced',
                'Normal',
                'Fast',
              ]),
            ],
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}

class _ProtectionSettings extends StatelessWidget {
  const _ProtectionSettings(this.guard);
  final BluetoothVolume guard;
  @override
  Widget build(BuildContext context) {
    final smart = guard.mode == Protection.smart;
    final setting = smart ? Option.bluetoothThreshold : Option.bluetoothLimit;
    return Column(
      children: [
        choice(Option.bluetoothProtection, 'Bluetooth volume protection', [
          'Off',
          'Smart protection',
          'Fixed limit',
        ]),
        if (guard.mode != Protection.off) ...[
          ListTile(
            title: Text(
              smart ? 'Media volume threshold' : 'Tunomize volume limit',
            ),
            subtitle: Text(
              smart
                  ? 'On connection or resume, pause above this Android media level. New devices start at up to 15% app volume. Adjust the player slider to remember a level for this device.'
                  : 'Cap the player slider on every Bluetooth output. Android media volume stays unchanged.',
            ),
          ),
          _VolumeLimit(key: ValueKey(setting), setting: setting),
          if (smart)
            ValueListenableBuilder(
              valueListenable: guard.active,
              builder: (context, output, _) {
                final address = output?.address;
                if (address == null) return const SizedBox.shrink();
                return ValueListenableBuilder(
                  valueListenable: guard.carSelected,
                  builder: (context, selected, _) => SwitchListTile(
                    value: selected,
                    title: const Text('Treat this device as a car'),
                    subtitle: Text(
                      'Skip the threshold for $address. Only enable for car speakers.',
                    ),
                    onChanged: (value) => guard.setCar(address, value),
                  ),
                );
              },
            ),
        ],
      ],
    );
  }
}

class _VolumeLimit extends StatefulWidget {
  const _VolumeLimit({super.key, required this.setting});
  final Option setting;
  @override
  State<_VolumeLimit> createState() => _VolumeLimitState();
}

class _VolumeLimitState extends State<_VolumeLimit> {
  double? drag;
  @override
  Widget build(BuildContext context) {
    final value = drag ?? widget.setting.value.toDouble();
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 20),
      child: Row(
        children: [
          Expanded(
            child: Slider(
              max: 100,
              divisions: 100,
              value: value,
              label: '${value.round()}%',
              onChanged: (v) => setState(() => drag = v),
              onChangeEnd: (v) {
                widget.setting.set(v.round());
                setState(() => drag = null);
              },
            ),
          ),
          Text('${value.round()}%'),
        ],
      ),
    );
  }
}

class ExtraSettings extends StatelessWidget {
  const ExtraSettings({super.key, required this.playback});
  final List<Widget> playback;
  void refresh(BuildContext context) {
    context.read<ArtistsRepository>().refresh();
    context.read<AlbumsRepository>().refresh();
    context.read<PlaylistsRepository>().refreshMostPlayed();
  }

  Future<void> devices(BuildContext context) async {
    final paired =
        await channel.invokeMapMethod<String, String>('devices') ?? {};
    final blocked = (await channel.invokeListMethod<String>('blocked') ?? [])
        .toSet();
    if (!context.mounted) return;
    final save = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, update) => AlertDialog(
          title: const Text('Bluetooth autoplay'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Checked devices can start playback. New devices are enabled by default.',
                ),
                if (paired.isEmpty)
                  const Text(
                    'Turn on Bluetooth and pair a device to see it here.',
                  ),
                for (final id in {...paired.keys, ...blocked})
                  CheckboxListTile(
                    value: !blocked.contains(id),
                    title: Text(paired[id] ?? 'Unavailable'),
                    subtitle: Text(id),
                    onChanged: (v) => update(() {
                      if (v != true) {
                        blocked.add(id);
                      } else {
                        blocked.remove(id);
                      }
                    }),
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
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (save == true) await channel.invokeMethod('blocked', blocked.toList());
  }

  Future<void> clearHistory(BuildContext context) async {
    final tracks = context.read<TracksRepository>();
    final lists = context.read<PlaylistsRepository>();
    final playlist = context.read<PlaylistViewModel>();
    final playback = context.read<PlaybackRepository>();
    final storage = context.read<StorageService>();
    final log = context.read<ListeningLog>();
    final db = await context.read<DatabaseService>().database;
    await log.flush();
    await db.transaction((txn) async {
      await txn.delete('listeningDays');
      await txn.delete('playEvents');
      await txn.delete('deletedAudio');
      await txn.update('trackMetadata', {'playCount': 0});
    });
    tracks.resetCounts();
    for (final song in playback.queue) {
      song.playCount = 0;
    }
    playback.currentTrack.value?.playCount = 0;
    await playlist.clearLast();
    await storage.forgetPlayback();
    await playback.clearRecent();
    await lists.refreshMostPlayed();
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsViewModel>();
    final guard = Platform.isAndroid
        ? context.read<PlaybackRepository>().protection
        : null;
    final albums = context.read<AlbumsRepository>();
    final images = PaintingBinding.instance.imageCache;
    final lyrics = LrcLib.shared.cache.values.fold<int>(
      0,
      (n, v) => n + utf8.encode(v.source).length,
    );
    Widget cacheSize(PreviewCache cache, int memory) => FutureBuilder<int>(
      future: cache.usage(),
      builder: (c, snapshot) => Text(
        [
          if (snapshot.hasData) '${cacheSizeLabel(snapshot.data!)} on disk',
          '${cacheSizeLabel(memory)} in memory',
        ].join(', '),
      ),
    );
    Future<void> run(Future<void> Function() action) async {
      try {
        await action();
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not apply setting: $e')),
          );
        }
      }
    }

    Widget toggle(Option o, String label, [String? note]) => SwitchListTile(
      title: Text(label),
      subtitle: note == null ? null : Text(note),
      value: o.enabled,
      onChanged: (v) => run(() async {
        final storage = context.read<StorageService>();
        final player = context.read<PlaybackRepository>();
        if (o == Option.wired) await channel.invokeMethod('wired', v);
        await o.set(v ? 1 : 0);
        if (o == Option.resume) {
          if (v) {
            await player.savePlaybackState();
          } else {
            await storage.forgetPlayback();
          }
        }
        if (o == Option.articles && context.mounted) refresh(context);
      }),
    );
    Widget group(
      String name,
      IconData icon,
      List<Widget> items, {
      bool alternate = false,
    }) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(name, icon, alternate: alternate),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(children: items),
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
    Widget confirm(
      String title,
      String message,
      Future<void> Function() action,
    ) => ListTile(
      title: Text(title),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => run(() async {
        final ok = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: Text('$title?'),
            content: Text(message),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Confirm'),
              ),
            ],
          ),
        );
        if (ok == true && context.mounted) {
          await action();
          if (context.mounted) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text('$title completed.')));
          }
        }
      }),
    );
    return Column(
      children: [
        group('Playback', Icons.graphic_eq_rounded, [
          ...playback,
          if (guard != null) _ProtectionSettings(guard),
          if (Platform.isAndroid && settings.bluetooth)
            ListTile(
              title: const Text('Choose Bluetooth devices'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => run(() => devices(context)),
            ),
          toggle(
            Option.replayGain,
            'ReplayGain',
            'Reduce loud tracks using MP3 ReplayGain tags from the next song. Quiet tracks are never boosted.',
          ),
          toggle(
            Option.silence,
            'Skip silence',
            'Trim quiet starts and ends from the next track.',
          ),
          toggle(
            Option.resume,
            'Resume playback',
            'Restore the queue and position on launch.',
          ),
          if (Platform.isAndroid)
            toggle(
              Option.wired,
              'Headphone autoplay',
              'Resume when wired headphones connect while Tunomize is running.',
            ),
        ]),
        group('Library and display', Icons.library_music_rounded, [
          toggle(
            Option.slideText,
            'Slide overflowing text',
            'Scroll long labels horizontally. Turn off to show an ellipsis.',
          ),
          toggle(
            Option.articles,
            'Ignore articles when sorting',
            'Skip A, An and The in titles, artists and albums.',
          ),
          toggle(Option.highlight, 'Highlight active lyrics line'),
          toggle(Option.lyricsAwake, 'Keep screen awake during lyrics'),
          toggle(Option.playingAwake, 'Keep screen awake during playback'),
        ], alternate: true),
        group('Privacy and storage', Icons.shield_rounded, [
          toggle(
            Option.private,
            'Private listening mode',
            'Pause listening statistics, recent plays and queue saving until switched off.',
          ),
          toggle(
            Option.offline,
            'Offline-only mode',
            'Block online artwork and lyrics lookups.',
          ),
          confirm(
            'Clear listening history',
            'Erase play counts, listening time, recent plays and the last playlist. Existing backups are unchanged.',
            () => clearHistory(context),
          ),
          StatefulBuilder(
            builder: (c, rebuild) => Column(
              children: [
                ListTile(
                  title: const Text('Artwork and image cache'),
                  subtitle: cacheSize(
                    PreviewCache.artwork,
                    albums.cacheBytes + images.currentSizeBytes,
                  ),
                  trailing: TextButton(
                    onPressed: () => run(() async {
                      await PreviewCache.artwork.usage(clear: true);
                      albums.clearCache();
                      images.clear();
                      if (c.mounted) rebuild(() {});
                    }),
                    child: const Text('Clear'),
                  ),
                ),
                ListTile(
                  title: const Text('Lyrics cache'),
                  subtitle: cacheSize(
                    PreviewCache.lyrics,
                    LrcLib.shared.cache.isEmpty ? 0 : lyrics,
                  ),
                  trailing: TextButton(
                    onPressed: () => run(() async {
                      await PreviewCache.lyrics.usage(clear: true);
                      LrcLib.shared.cache.clear();
                      if (c.mounted) rebuild(() {});
                    }),
                    child: const Text('Clear'),
                  ),
                ),
              ],
            ),
          ),
        ]),
        group('Backups and reset', Icons.restore_rounded, [
          choice(Option.backups, 'Automatic backups', [
            'Off',
            'Daily',
            'Weekly',
          ]),
          if (Option.backups.enabled)
            ValueListenableBuilder(
              valueListenable: context.read<BackupSchedule>().status,
              builder: (c, status, _) => ListTile(
                title: Text(status),
                subtitle: const Text(
                  'Keeps one local copy while the app runs. Missed backups run at launch. Tap to restore.',
                ),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const BackupScreen()),
                ),
              ),
            ),
          confirm(
            'Reset settings to defaults',
            'Keep your music folders, playlists, saved files and listening history.',
            () async {
              await settings.reset();
              await guard?.reset();
              equalizer.update(false, PlaybackEq.presets['Flat']!);
              await (await SharedPreferences.getInstance()).remove(
                'player.visualizer',
              );
              if (context.mounted) refresh(context);
            },
          ),
        ], alternate: true),
      ],
    );
  }
}
