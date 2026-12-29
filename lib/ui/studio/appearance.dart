import 'package:tunomize/ui/core/section_reveal.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/data/services/options.dart';
import 'package:tunomize/ui/player/player_view_model.dart';
import 'package:tunomize/ui/settings/settings_view_model.dart';
import 'studio_screen.dart';
import 'package:tunomize/ui/core/main_drawer.dart';

class StudioTabs extends StatelessWidget {
  const StudioTabs({super.key});
  @override
  Widget build(BuildContext context) => const DefaultTabController(
    length: 2,
    child: Column(
      children: [
        TabBar(
          mouseCursor: WidgetStateMouseCursor.clickable,
          tabs: [
            Tab(text: 'Appearance'),
            Tab(text: 'MP3 volume'),
          ],
        ),
        Expanded(child: TabBarView(children: [_Appearance(), StudioScreen()])),
      ],
    ),
  );
}

const extraThemeOptions = [
  Option.indicator,
  Option.translucent,
  Option.adaptivePlayer,
  Option.playerLayout,
  Option.customAccent,
];
const themeOptions = [
  ...extraThemeOptions,
  Option.amoled,
  Option.blur,
  Option.intensity,
  Option.corners,
  Option.density,
  Option.motion,
];

Map<String, dynamic> themeDataFor(SettingsViewModel settings) => {
  'tunomizeTheme': 1,
  'dark': settings.isDarkTheme,
  'palette': settings.palette,
  'artwork': settings.artworkTheme,
  for (final o in themeOptions) o.name: o.value,
};

Map<String, dynamic> decodeTheme(String input) {
  final data = jsonDecode(input);
  if (data is! Map<String, dynamic> ||
      data['tunomizeTheme'] != 1 ||
      data['dark'] is! bool ||
      data['artwork'] is! bool) {
    throw const FormatException();
  }
  void check(String name, int max) {
    final value = data[name];
    if (value is! int || value < 0 || value > max) {
      throw const FormatException();
    }
  }

  if (data['palette'] is int) {
    data['palette'] = SettingsViewModel.resolvePalette(data['palette']);
  }
  check('palette', SettingsViewModel.palettes.length - 1);
  for (final o in themeOptions) {
    if (extraThemeOptions.contains(o)) {
      data.putIfAbsent(o.name, () => o.initial);
    }
    check(o.name, o.max);
  }
  return data;
}

Future<void> _apply(
  SettingsViewModel settings,
  Map<String, dynamic> data,
) async {
  settings.setPalette(data['palette']);
  settings.setArtworkTheme(data['artwork']);
  await settings.setDarkTheme(data['dark']);
  for (final o in themeOptions) {
    await o.set(data[o.name]);
  }
}

class _Appearance extends StatelessWidget {
  const _Appearance();
  Future<void> transfer(BuildContext context, bool save) async {
    final settings = context.read<SettingsViewModel>();
    final messenger = ScaffoldMessenger.of(context);
    final original = themeDataFor(settings);
    try {
      if (save) {
        final file = await FilePicker.saveFile(
          fileName: 'Tunomize-theme.json',
          bytes: utf8.encode(jsonEncode(original)),
          mimeType: 'application/json',
          dialogTitle: 'Export theme',
        );
        if (file == null) return;
      } else {
        final file = await FilePicker.pickFile(
          type: FileType.custom,
          allowedExtensions: ['json'],
          dialogTitle: 'Import theme',
        );
        if (file == null) return;
        final buffer = BytesBuilder();
        await for (final chunk in file.readAsByteStream()) {
          if (buffer.length + chunk.length > 16384) {
            throw const FormatException();
          }
          buffer.add(chunk);
        }
        final data = decodeTheme(utf8.decode(buffer.takeBytes()));
        if (!context.mounted) return;
        await _apply(settings, data);
      }
      if (messenger.mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(save ? 'Theme exported' : 'Theme applied'),
            action: save
                ? null
                : SnackBarAction(
                    label: 'Undo',
                    onPressed: () => _apply(settings, original),
                  ),
          ),
        );
      }
    } catch (error) {
      if (messenger.mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              error is FormatException
                  ? 'Choose a valid Tunomize theme.'
                  : 'Could not complete theme transfer.',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsViewModel>();
    final theme = Theme.of(context);

    Widget slider(String label, Option o, String unit) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('$label  ·  ${o.value}$unit', style: theme.textTheme.titleSmall),
        Slider(
          mouseCursor: WidgetStateMouseCursor.clickable,
          value: o.value.toDouble(),
          max: o.max.toDouble(),
          divisions: o.max,
          onChanged: (v) {
            if (v.round() != o.value) o.set(v.round());
          },
        ),
      ],
    );
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: SectionReveal.list(
          padding: const EdgeInsets.all(16),
          children: [
            _Preview(),
            const SizedBox(height: 20),
            Text('Color palette', style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = ((constraints.maxWidth + 8) / 96).floor().clamp(
                  1,
                  SettingsViewModel.palettes.length,
                );
                final width =
                    (constraints.maxWidth - 8 * (columns - 1)) / columns;
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final (i, p)
                        in SettingsViewModel.palettes.entries.indexed)
                      SizedBox(
                        width: width,
                        child: _PaletteCard(
                          name: p.key,
                          seed: p.value,
                          selected:
                              settings.palette == i &&
                              !settings.artworkTheme &&
                              !Option.customAccent.enabled,
                          onTap: () {
                            settings.setArtworkTheme(false);
                            settings.setPalette(i);
                          },
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            ListTile(
              mouseCursor: WidgetStateMouseCursor.clickable,
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(backgroundColor: settings.seed),
              title: const Text('Custom accent'),
              subtitle: Text(
                '#${settings.seed.toARGB32().toRadixString(16).substring(2).toUpperCase()}',
              ),
              onTap: () async {
                String hex = settings.seed
                    .toARGB32()
                    .toRadixString(16)
                    .substring(2);
                final key = GlobalKey<FormState>();
                final rgb = await showDialog<int>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Custom accent'),
                    content: Form(
                      key: key,
                      child: TextFormField(
                        initialValue: hex,
                        autofocus: true,
                        decoration: const InputDecoration(
                          prefixText: '#',
                          labelText: 'Hex color',
                        ),
                        onChanged: (v) =>
                            hex = v.trim().replaceFirst(RegExp(r'^#'), ''),
                        validator: (_) =>
                            RegExp(r'^[a-fA-F0-9]{6}$').hasMatch(hex)
                            ? null
                            : 'Enter six hex digits',
                      ),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Cancel'),
                      ),
                      FilledButton(
                        onPressed: () {
                          if (key.currentState!.validate()) {
                            Navigator.pop(ctx, int.parse(hex, radix: 16));
                          }
                        },
                        child: const Text('Apply'),
                      ),
                    ],
                  ),
                );
                if (rgb != null && context.mounted) {
                  settings.setArtworkTheme(false);
                  Option.customAccent.set(rgb + 1);
                }
              },
            ),
            SwitchListTile(
              mouseCursor: WidgetStateMouseCursor.clickable,
              contentPadding: EdgeInsets.zero,
              title: const Text('Use album colors'),
              value: settings.artworkTheme,
              onChanged: settings.setArtworkTheme,
            ),
            SwitchListTile(
              mouseCursor: WidgetStateMouseCursor.clickable,
              contentPadding: EdgeInsets.zero,
              title: const Text('Dark mode'),
              value: settings.isDarkTheme,
              onChanged: settings.setDarkTheme,
            ),
            SwitchListTile(
              mouseCursor: WidgetStateMouseCursor.clickable,
              contentPadding: EdgeInsets.zero,
              title: const Text('Pure black surfaces'),
              subtitle: const Text('For OLED displays in dark mode'),
              value: Option.amoled.enabled,
              onChanged: (v) {
                if (v) settings.setDarkTheme(true);
                Option.amoled.set(v ? 1 : 0);
              },
            ),
            const Divider(height: 32),
            Text('Player', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            SwitchListTile(
              mouseCursor: WidgetStateMouseCursor.clickable,
              contentPadding: EdgeInsets.zero,
              title: const Text('Preview next song in mini player'),
              value: Option.nextPreview.enabled,
              onChanged: (v) => Option.nextPreview.set(v ? 1 : 0),
            ),
            if (Theme.of(context).platform == TargetPlatform.windows)
              SwitchListTile(
                mouseCursor: WidgetStateMouseCursor.clickable,
                contentPadding: EdgeInsets.zero,
                title: const Text('Show artwork in compact player'),
                value: Option.compactArtwork.enabled,
                onChanged: (v) => Option.compactArtwork.set(v ? 1 : 0),
              ),
            SwitchListTile(
              mouseCursor: WidgetStateMouseCursor.clickable,
              contentPadding: EdgeInsets.zero,
              title: const Text('Translucent player panel'),
              value: Option.translucent.enabled,
              onChanged: (v) => Option.translucent.set(v ? 1 : 0),
            ),
            SwitchListTile(
              mouseCursor: WidgetStateMouseCursor.clickable,
              contentPadding: EdgeInsets.zero,
              title: const Text('Adaptive album colors'),
              subtitle: const Text(
                'Tint the player with the current cover independently of the app palette.',
              ),
              value: Option.adaptivePlayer.enabled,
              onChanged: (v) => Option.adaptivePlayer.set(v ? 1 : 0),
            ),
            for (final (title, option, labels) in [
              (
                'Current track indicator',
                Option.indicator,
                ['Tint', 'Accent bar', 'Equalizer'],
              ),
              (
                'Immersive player layout',
                Option.playerLayout,
                ['Automatic', 'Stacked', 'Side by side'],
              ),
              (
                'Layout density',
                Option.density,
                ['Compact', 'Comfortable', 'Spacious'],
              ),
              ('Fourth navigation shortcut', Option.shortcut, shortcutNames),
            ]) ...[
              const SizedBox(height: 12),
              Text(title, style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              Wrap(
                runSpacing: 8,
                spacing: 8,
                children: [
                  for (final (index, label) in labels.indexed)
                    ChoiceChip(
                      mouseCursor: WidgetStateMouseCursor.clickable,
                      showCheckmark: false,
                      label: Text(label),
                      selected: option.value == index,
                      onSelected: (_) => option.set(index),
                    ),
                ],
              ),
            ],
            const Divider(height: 32),
            slider('Background opacity', Option.intensity, '%'),
            slider('Background blur', Option.blur, ''),
            slider('Artwork corners', Option.corners, ' px'),
            const SizedBox(height: 16),
            Center(
              child: Wrap(
                alignment: WrapAlignment.center,
                runSpacing: 8,
                spacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => transfer(context, false),
                    icon: const Icon(Icons.file_open_outlined),
                    label: const Text('Import theme'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () => transfer(context, true),
                    icon: const Icon(Icons.file_download_outlined),
                    label: const Text('Export theme'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PaletteCard extends StatelessWidget {
  const _PaletteCard({
    required this.name,
    required this.seed,
    required this.selected,
    required this.onTap,
  });
  final String name;
  final Color seed;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final palette = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: Theme.of(context).brightness,
      dynamicSchemeVariant: DynamicSchemeVariant.vibrant,
    );
    return Semantics(
      selected: selected,
      button: true,
      child: SizedBox(
        width: double.infinity,
        child: Card(
          margin: EdgeInsets.zero,
          color: palette.surfaceContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: selected ? palette.primary : palette.outlineVariant,
              width: selected ? 2 : 1,
            ),
          ),
          child: InkWell(
            mouseCursor: WidgetStateMouseCursor.clickable,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                children: [
                  SizedBox(
                    height: 32,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(9),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            flex: 2,
                            child: ColoredBox(
                              color: palette.primary,
                              child: selected
                                  ? Icon(
                                      Icons.check_rounded,
                                      color: palette.onPrimary,
                                    )
                                  : null,
                            ),
                          ),
                          Expanded(
                            child: ColoredBox(
                              color: palette.secondaryContainer,
                            ),
                          ),
                          Expanded(child: ColoredBox(color: palette.tertiary)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    name,
                    style: TextStyle(
                      color: palette.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerViewModel>();
    final cover = player.selectedAlbumCover.value;
    final colors = Theme.of(context).colorScheme;
    final blur = Option.blur.value.toDouble();
    final image = cover == null || cover.isEmpty
        ? null
        : Image.memory(
            cover,
            fit: BoxFit.cover,
            cacheWidth: 400,
            errorBuilder: (_, _, _) => const Icon(Icons.album_rounded),
          );
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [colors.primaryContainer, colors.surface],
                ),
              ),
              child: Opacity(
                opacity: Option.intensity.value / 100,
                child: ImageFiltered(
                  imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
                  child: image ?? _SampleCover(),
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.all(12.0 + Option.density.value * 4),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(
                    Option.corners.value.toDouble(),
                  ),
                  child: SizedBox.square(
                    dimension: 88,
                    child: image ?? _SampleCover(),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        player.selectedTrack.value?.title ?? 'Player preview',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        player.selectedTrack.value?.artist ?? 'Tunomize',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 8),
                      const LinearProgressIndicator(value: .42),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.play_circle_fill_rounded,
                  size: 36,
                  color: colors.primary,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SampleCover extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [c.primary, c.tertiary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Icon(Icons.album_rounded, color: c.onPrimary, size: 48),
    );
  }
}
