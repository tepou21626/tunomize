import 'package:material_ui/material_ui.dart';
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
              for (final (i, hz) in PlaybackEq.frequencies.indexed)
                Row(
                  children: [
                    SizedBox(
                      width: 56,
                      child: Text(hz < 1000 ? '$hz Hz' : '${hz / 1000} kHz'),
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
