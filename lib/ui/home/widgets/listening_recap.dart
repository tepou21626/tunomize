import 'dart:ui' as ui;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:material_ui/material_ui.dart';
import 'package:tunomize/data/services/database_service.dart';

class ListeningRecap extends StatefulWidget {
  const ListeningRecap(this.rows, {super.key});
  final List<Map<String, Object?>> rows;
  @override
  State<ListeningRecap> createState() => _RecapState();
}

class _RecapState extends State<ListeningRecap> {
  final card = GlobalKey();
  String? selected;
  Future<void> save(String period) async {
    try {
      final boundary =
          card.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 2);
      try {
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await FilePicker.saveFile(
          fileName: 'Tunomize-$period.png',
          mimeType: 'image/png',
          bytes: bytes!.buffer.asUint8List(),
        );
      } finally {
        image.dispose();
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not export recap.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final days = {for (final row in widget.rows) row['day'] as String: row};
    if (days.isEmpty) return const SizedBox.shrink();
    final keys = days.keys.toList()..sort();
    final periods = {
      for (final key in keys.reversed) ...[
        key.substring(0, 4),
        key.substring(0, 7),
      ],
    };
    final period = periods.contains(selected) ? selected! : periods.first;
    final year = int.parse(period.substring(0, 4));
    final month = period.length == 7 ? int.parse(period.substring(5)) : null;
    final start = DateTime.utc(year, month ?? 1);
    final end = month == null
        ? DateTime.utc(year + 1)
        : DateTime.utc(year, month + 1);
    int plays = 0, ms = 0, active = 0, streak = 0, best = 0;
    final cells = <Widget>[];
    final theme = Theme.of(context);
    for (
      var date = start;
      date.isBefore(end);
      date = date.add(const Duration(days: 1))
    ) {
      final key = DatabaseService.dayKey(date);
      final row = days[key];
      final count = row?['plays'] as int? ?? 0;
      final time = row?['millis'] as int? ?? 0;
      plays += count;
      ms += time;
      if (time > 0 || count > 0) {
        active++;
        streak++;
        if (streak > best) best = streak;
      } else {
        streak = 0;
      }
      cells.add(
        Tooltip(
          message: '$key · $count plays · ${time ~/ 60000} min',
          child: Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(2),
              color: theme.colorScheme.primary.withValues(
                alpha: time == 0 && count == 0
                    ? 0.08
                    : (.32 + time / 5400000).clamp(.32, 1),
              ),
            ),
          ),
        ),
      );
    }
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: DropdownButton<String>(
                value: period,
                isExpanded: true,
                items: [
                  for (final key in periods)
                    DropdownMenuItem(value: key, child: Text('$key recap')),
                ],
                onChanged: (v) => setState(() => selected = v),
              ),
            ),
            IconButton(
              tooltip: 'Save recap as PNG',
              onPressed: () => save(period),
              icon: const Icon(Icons.save_alt),
            ),
          ],
        ),
        RepaintBoundary(
          key: card,
          child: ColoredBox(
            color: theme.colorScheme.surfaceContainerHigh,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Tunomize · $period', style: theme.textTheme.labelLarge),
                  Text(
                    '${ms ~/ 3600000}h ${ms ~/ 60000 % 60}m · $plays plays',
                    style: theme.textTheme.titleLarge,
                  ),
                  Text('$active active days · Best streak $best days'),
                  const SizedBox(height: 12),
                  Wrap(spacing: 3, runSpacing: 3, children: cells),
                  const SizedBox(height: 8),
                  const Text(
                    'Each square is a day. Darker squares mean more listening time.',
                  ),
                ],
              ),
            ),
          ),
        ),
        const Divider(),
      ],
    );
  }
}
