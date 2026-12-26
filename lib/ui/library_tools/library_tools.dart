import 'library_health_screen.dart';
import 'package:tunomize/ui/core/section_title.dart';
import 'package:tunomize/ui/core/section_reveal.dart';
import 'package:tunomize/ui/core/desktop_hover.dart';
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
    final colors = theme.colorScheme;
    final titleStyle = theme.textTheme.titleLarge!;
    final bodyStyle = theme.textTheme.bodyMedium!.copyWith(
      color: colors.onSurfaceVariant,
      height: 1.45,
    );

    Widget tool(
      Color tint,
      IconData icon,
      String title,
      String description,
      Widget page,
    ) {
      return DesktopHover.item(
        child: Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: Ink(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  tint.withValues(alpha: .13),
                  tint.withValues(alpha: 0),
                ],
              ),
            ),
            child: InkWell(
              mouseCursor: SystemMouseCursors.click,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: tint.withValues(alpha: .13),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(11),
                            child: Icon(icon, size: 24, color: tint),
                          ),
                        ),
                        const Spacer(),
                        Icon(
                          Icons.arrow_forward_rounded,
                          color: colors.onSurfaceVariant,
                          size: 20,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(title, style: titleStyle),
                    const SizedBox(height: 6),
                    Text(description, style: bodyStyle),
                  ],
                ),
              ),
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
          ),
        ),
      );
    }

    final cards = [
      (
        colors.primary,
        Icons.health_and_safety_outlined,
        "Library health",
        "Find missing details, check files and review possible MP3 field swaps.",
        const LibraryHealthScreen(),
      ),
      (
        colors.primary,
        Icons.devices,
        'Device transfer',
        'Transfer MP3s and merge library data over your local network.',
        const DeviceTransferScreen(),
      ),
      (
        colors.tertiary,
        Icons.content_copy_rounded,
        'Duplicate finder',
        'Compare identical files and songs with matching titles and artists.',
        const Duplicates(),
      ),
      (
        colors.secondary,
        Icons.edit_note_rounded,
        'Batch editor',
        'Change the artist, album, year or genres, or add tags to several songs.',
        const BatchEditor(),
      ),
      (
        colors.primary,
        Icons.settings_backup_restore_rounded,
        'Backup and restore',
        'Transfer playlists, likes, listening history and preferences.',
        const BackupScreen(),
      ),
    ];
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: SectionReveal(
          builder: (reveal) => ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const SectionTitle('Library tools', Icons.folder_copy_rounded),
              const SizedBox(height: 20),
              LayoutBuilder(
                builder: (_, box) {
                  final wide = box.maxWidth >= 640;
                  final width = wide ? (box.maxWidth - 16) / 2 : box.maxWidth;
                  // Measure the longest copy at the current accessibility text scale.
                  double height(String text, TextStyle style) {
                    final painter = TextPainter(
                      text: TextSpan(text: text, style: style),
                      textDirection: Directionality.of(context),
                      textScaler: MediaQuery.textScalerOf(context),
                    )..layout(maxWidth: (width - 40).clamp(1, double.infinity));
                    final result = painter.height.ceilToDouble();
                    painter.dispose();
                    return result;
                  }

                  final maxCopy = cards
                      .map(
                        (card) =>
                            height(card.$3, titleStyle) +
                            height(card.$4, bodyStyle),
                      )
                      .reduce((a, b) => a > b ? a : b);

                  return Wrap(
                    spacing: 16,
                    runSpacing: 16,
                    children: [
                      for (final (i, card) in cards.indexed)
                        SizedBox(
                          width: width,
                          height: 40 + 46 + 16 + 6 + maxCopy,
                          child: reveal(
                            i,
                            tool(card.$1, card.$2, card.$3, card.$4, card.$5),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
