import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/data/repositories/playback_repository.dart';

class QueueModes extends StatelessWidget {
  const QueueModes({super.key});

  @override
  Widget build(BuildContext context) {
    final player = context.read<PlaybackRepository>();
    return ListenableBuilder(
      listenable: Listenable.merge([player.shuffle, player.repeat]),
      builder: (context, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton.filledTonal(
            tooltip: 'Shuffle',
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
        final tracks = player.queue;
        final current = player.currentIndex.value;
        return Column(
          children: [
            ListTile(
              title: Text(
                'Play queue',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              subtitle: current == null
                  ? null
                  : Text('Track ${current + 1} of ${tracks.length}'),
              trailing: tracks.isEmpty ? null : const QueueModes(),
            ),
            const Divider(height: 1),
            Expanded(
              child: tracks.isEmpty
                  ? const Center(
                      child: Text('Play a song to start your queue.'),
                    )
                  : ReorderableListView.builder(
                      buildDefaultDragHandles: false,
                      itemCount: tracks.length,
                      onReorderItem: player.moveTrack,
                      itemBuilder: (context, index) {
                        final track = tracks[index];
                        return ListTile(
                          key: ValueKey((track.path, index)),
                          selected: index == current,
                          selectedTileColor: Theme.of(
                            context,
                          ).colorScheme.secondaryContainer,
                          leading: ReorderableDragStartListener(
                            index: index,
                            child: const SizedBox(
                              width: 36,
                              height: 48,
                              child: Icon(Icons.drag_handle),
                            ),
                          ),
                          title: Text(
                            track.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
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
          ],
        );
      },
    );
  }
}
