import 'package:tunomize/ui/core/overflow_label.dart';
import 'package:tunomize/domain/smart_shuffle.dart';
import 'package:tunomize/ui/core/library_panel.dart';
import 'package:tunomize/ui/core/indexed_scroll.dart';
import 'package:tunomize/ui/core/desktop_hover.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/data/repositories/playback_repository.dart';
import 'queue_tools.dart';

Future<void> _chooseShuffle(
  BuildContext context,
  PlaybackRepository player,
) async {
  final mode = await showDialog<ShuffleMode>(
    context: context,
    builder: (context) => SimpleDialog(
      title: const Text('Smart Shuffle'),
      children: [
        for (final mode in ShuffleMode.values)
          ListTile(
            selected: player.shuffleMode.value == mode,
            leading: Icon(
              player.shuffleMode.value == mode
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
            ),
            title: Text(mode.label),
            subtitle: Text(mode.description),
            onTap: () => Navigator.pop(context, mode),
          ),
      ],
    ),
  );
  if (mode != null) player.selectShuffleMode(mode);
}

class QueueModes extends StatelessWidget {
  const QueueModes({super.key, this.spacing = 0});

  final double spacing;

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlaybackRepository>();
    return ListenableBuilder(
      listenable: Listenable.merge([
        player.shuffle,
        player.repeat,
        player.shuffleMode,
      ]),
      builder: (context, _) => Row(
        spacing: spacing,
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton.filledTonal(
            tooltip:
                'Shuffle · ${player.shuffleMode.value.label} (hold for modes)',
            onLongPress: () => _chooseShuffle(context, player),
            isSelected: player.shuffle.value,
            onPressed: player.toggleShuffle,
            icon: const Icon(Icons.shuffle),
          ),
          IconButton.filledTonal(
            tooltip: 'Repeat queue',
            isSelected: player.repeat.value,
            onPressed: player.toggleRepeat,
            icon: const Icon(Icons.repeat),
          ),
        ],
      ),
    );
  }
}

class QueueScreen extends StatelessWidget {
  const QueueScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlaybackRepository>();
    return ListenableBuilder(
      listenable: Listenable.merge([player.queueChanged, player.currentIndex]),
      builder: (context, _) {
        final extent =
            80.0 +
            (MediaQuery.textScalerOf(context).scale(16) - 16).clamp(0, 100) *
                2.5;
        final tracks = player.queue;
        final current = player.currentIndex.value;
        return Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            spacing: 12,
            children: [
              LibraryPanel(
                child: ListTile(
                  title: InkWell(
                    onTap: () => openQueueTools(context, player),
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'Play queue',
                          style: Theme.of(context).appBarTheme.titleTextStyle,
                        ),
                        const Icon(Icons.expand_more),
                      ],
                    ),
                  ),
                  subtitle: current == null
                      ? null
                      : Text('Track ${current + 1} of ${tracks.length}'),
                  trailing: tracks.isEmpty
                      ? null
                      : const QueueModes(spacing: 12),
                ),
              ),
              if (current != null)
                TextButton.icon(
                  onPressed: () => _chooseShuffle(context, player),
                  icon: const Icon(Icons.shuffle),
                  label: Text(
                    'Smart Shuffle · ${player.shuffleMode.value.label} ${player.shuffle.value ? "" : "(off)"}'
                        .trim(),
                  ),
                ),
              Expanded(
                child: LibraryPanel(
                  child: tracks.isEmpty
                      ? Center(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                CircleAvatar(
                                  radius: 32,
                                  backgroundColor: Theme.of(
                                    context,
                                  ).colorScheme.primaryContainer,
                                  foregroundColor: Theme.of(
                                    context,
                                  ).colorScheme.onPrimaryContainer,
                                  child: const Icon(
                                    Icons.queue_music_rounded,
                                    size: 32,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  'Your queue is empty',
                                  style: Theme.of(context).textTheme.titleLarge,
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 6),
                                const Text(
                                  'Play a song to start your queue.',
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          ),
                        )
                      : IndexedScroll(
                          initialIndex: current ?? 0,
                          count: tracks.length,
                          extent: extent,
                          label: (i) => '${i + 1} / ${tracks.length}',
                          builder: (controller) => ReorderableListView.builder(
                            scrollController: controller,
                            itemExtent: extent,
                            buildDefaultDragHandles: false,
                            itemCount: tracks.length,
                            onReorderItem: player.moveTrack,
                            itemBuilder: (context, index) {
                              final track = tracks[index];
                              return ListTile(
                                key: ValueKey((track.path, index)),
                                selected: index == current,
                                mouseCursor: SystemMouseCursors.click,
                                leading: ReorderableDragStartListener(
                                  index: index,
                                  child: const DesktopHover(
                                    child: SizedBox(
                                      width: 36,
                                      height: 48,
                                      child: Icon(Icons.drag_handle),
                                    ),
                                  ),
                                ),
                                title: OverflowLabel(
                                  track.title,
                                  style: index == current
                                      ? const TextStyle(
                                          fontWeight: FontWeight.w800,
                                        )
                                      : null,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: OverflowLabel(
                                  track.artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                onTap: () => player.playAtIndex(index),
                                trailing: IconButton(
                                  tooltip: 'Remove from queue',
                                  icon: const Icon(Icons.close),
                                  onPressed: () => player.removeTrack(index),
                                ),
                              );
                            },
                          ),
                        ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
