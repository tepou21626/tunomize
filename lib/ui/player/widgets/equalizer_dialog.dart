import 'package:material_ui/material_ui.dart';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:tunomize/data/services/equalizer.dart';

class EqualizerDialog extends StatelessWidget {
  const EqualizerDialog({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: equalizer,
    builder: (context, _) {
      final eq = equalizer;
      return AlertDialog(
        scrollable: true,
        title: Row(
          children: [
            const Expanded(child: Text('Equalizer')),
            Switch(
              value: eq.enabled,
              onChanged: (on) => eq.update(on, eq.gains),
            ),
          ],
        ),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (eq.deviceProfile)
                const Text('Saved for this Bluetooth device'),
              if (Platform.isWindows) ...[
                const Text('Tap a frequency to adjust its center and Q.'),
                const SizedBox(height: 12),
              ],
              Wrap(
                spacing: 6,
                children: [
                  for (final preset in PlaybackEq.presets.entries)
                    ChoiceChip(
                      mouseCursor: WidgetStateMouseCursor.clickable,
                      label: Text(preset.key),
                      selected: listEquals(eq.gains, preset.value),
                      onSelected: (_) => eq.update(true, preset.value),
                    ),
                ],
              ),
              for (final (i, hz) in eq.centers.indexed)
                Row(
                  children: [
                    SizedBox(
                      width: 56,
                      child: InkWell(
                        onTap: !Platform.isWindows
                            ? null
                            : () async {
                                var center = hz.toDouble(), q = eq.quality[i];
                                final apply = await showDialog<bool>(
                                  context: context,
                                  builder: (c) => StatefulBuilder(
                                    builder: (c, refresh) => AlertDialog(
                                      title: Text('Band ${i + 1}'),
                                      scrollable: true,
                                      content: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text('${center.round()} Hz'),
                                          Slider(
                                            min: 20,
                                            max: 20000,
                                            value: center,
                                            onChanged: (v) =>
                                                refresh(() => center = v),
                                          ),
                                          Text('Q ${q.toStringAsFixed(1)}'),
                                          Slider(
                                            min: .1,
                                            max: 10,
                                            divisions: 99,
                                            value: q,
                                            onChanged: (v) =>
                                                refresh(() => q = v),
                                          ),
                                        ],
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () => refresh(() {
                                            center = PlaybackEq.frequencies[i]
                                                .toDouble();
                                            q = .7;
                                          }),
                                          child: const Text('Reset'),
                                        ),
                                        TextButton(
                                          onPressed: () => Navigator.pop(c),
                                          child: const Text('Cancel'),
                                        ),
                                        FilledButton(
                                          onPressed: () =>
                                              Navigator.pop(c, true),
                                          child: const Text('Apply'),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                                if (apply == true) {
                                  eq.centers = [...eq.centers]
                                    ..[i] = center.round();
                                  eq.quality = [...eq.quality]..[i] = q;
                                  eq.update(true, eq.gains);
                                }
                              },
                        child: Text(hz < 1000 ? '$hz Hz' : '${hz / 1000} kHz'),
                      ),
                    ),
                    Expanded(
                      child: Slider(
                        min: -10,
                        max: 10,
                        divisions: 20,
                        value: eq.gains[i].toDouble(),
                        onChanged: (v) =>
                            eq.update(true, [...eq.gains]..[i] = v.round()),
                      ),
                    ),
                    SizedBox(
                      width: 46,
                      child: Text(
                        '${eq.gains[i]} dB',
                        textAlign: TextAlign.end,
                      ),
                    ),
                  ],
                ),
              if (eq.unavailable)
                Text(
                  'Equalizer unavailable on this output.',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Done'),
          ),
        ],
      );
    },
  );
}
