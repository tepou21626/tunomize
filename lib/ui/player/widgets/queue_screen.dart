import 'package:tunomize/ui/core/track_artwork_widget.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'package:tunomize/ui/playlists/widgets/playlists_screen.dart';
import 'package:tunomize/ui/playlists/playlist_view_model.dart';
import 'package:tunomize/domain/smart_shuffle.dart';
import 'package:tunomize/ui/core/library_panel.dart';
import 'package:tunomize/ui/core/desktop_hover.dart';
import 'package:tunomize/ui/core/indexed_scroll.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/data/repositories/playback_repository.dart';
import 'queue_tools.dart';
import 'package:tunomize/ui/core/playback_motion.dart';

Future<void> _chooseShuffle(
  BuildContext context,
  PlaybackRepository player,
) async {
  final mode = await showModalBottomSheet<ShuffleMode>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          ListTile(
            title: Text(
              'Smart Shuffle',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          for (final mode in ShuffleMode.values)
            ListTile(
              leading: CircleAvatar(
                child: Icon(switch (mode) {
                  ShuffleMode.random => Icons.shuffle,
                  ShuffleMode.balanced => Icons.balance,
                  ShuffleMode.discovery => Icons.explore,
                  ShuffleMode.favorites => Icons.favorite,
                  ShuffleMode.fresh => Icons.history,
                }),
              ),
              selected:
                  player.shuffle.value && player.shuffleMode.value == mode,
              trailing: player.shuffle.value && player.shuffleMode.value == mode
                  ? const Icon(Icons.check_rounded)
                  : null,
              title: Text(mode.label),
              subtitle: Text(mode.description),
              onTap: () => Navigator.pop(context, mode),
            ),
        ],
      ),
    ),
  );
  if (mode != null) player.selectShuffleMode(mode);
}

class ShuffleChip extends StatelessWidget {
  const ShuffleChip({super.key});
  @override
  Widget build(BuildContext context) {
    final player = context.read<PlaybackRepository>();
    return ListenableBuilder(
      listenable: Listenable.merge([player.shuffle, player.shuffleMode]),
      builder: (_, _) => ActionChip(
        mouseCursor: SystemMouseCursors.click,
        avatar: const Icon(Icons.expand_more_rounded, size: 18),
        label: Text(
          player.shuffle.value
              ? player.shuffleMode.value.label
              : 'Smart Shuffle',
        ),
        onPressed: () => _chooseShuffle(context, player),
      ),
    );
  }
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
            icon: ModeIcon(Icons.shuffle, player.shuffle.value),
          ),
          IconButton.filledTonal(
            tooltip: 'Repeat queue',
            isSelected: player.repeat.value,
            onPressed: player.toggleRepeat,
            icon: ModeIcon(Icons.repeat, player.repeat.value),
          ),
        ],
      ),
    );
  }
}

class QueueScreen extends StatefulWidget {
  const QueueScreen({super.key});
  @override
  State<QueueScreen> createState() => _QueueState();
}

class _QueueState extends State<QueueScreen> {
  bool hideHistory = false;
  @override
  Widget build(BuildContext context) {
    final player = context.read<PlaybackRepository>();
    return ListenableBuilder(
      listenable: Listenable.merge([player.queueChanged, player.currentIndex]),
      builder: (context, _) {
        final tracks = player.queue;
        final current = player.currentIndex.value;
        final showArt = context.watch<CollectionViewModel?>() != null;
        final remaining = tracks.length - (current ?? -1) - 1;
        final offset = hideHistory ? current ?? 0 : 0;
        final minutes = tracks
            .skip((current ?? -1) + 1)
            .fold(Duration.zero, (d, t) => d + t.duration)
            .inMinutes;
        final extent =
            80.0 +
            (MediaQuery.textScalerOf(context).scale(16) - 16).clamp(0, 100) *
                2.5;
        void remove(int index) {
          final undo = player.removeWithUndo(index);
          final revision = player.queueChanged.value;
          final messenger = ScaffoldMessenger.of(context);
          messenger
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text('Removed ${tracks[index].title}'),
                action: SnackBarAction(
                  label: 'Undo',
                  onPressed: () {
                    if (player.queueChanged.value == revision) {
                      undo();
                    } else {
                      messenger.showSnackBar(
                        const SnackBar(
                          content: Text('Queue changed. Could not undo.'),
                        ),
                      );
                    }
                  },
                ),
              ),
            );
        }

        return Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            spacing: 8,
            children: [
              LibraryPanel(
                child: ListTile(
                  horizontalTitleGap: 20,
                  title: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: DesktopHover(
                      scale: 1.02,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        hoverColor: Colors.transparent,
                        mouseCursor: SystemMouseCursors.click,
                        onTap: () => openQueueTools(context, player),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 4,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            spacing: 4,
                            children: [
                              Flexible(child: Text('Play queue')),
                              Icon(Icons.expand_more, size: 20),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  subtitle: current == null
                      ? null
                      : Padding(
                          padding: const EdgeInsetsDirectional.only(start: 6),
                          child: Text(
                            'Track ${current + 1} of ${tracks.length}',
                          ),
                        ),
                  trailing: tracks.isEmpty
                      ? null
                      : const QueueModes(spacing: 6),
                ),
              ),
              if (current != null)
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const ShuffleChip(),
                    if (current > 0)
                      IconButton(
                        tooltip: hideHistory ? 'Show history' : 'Hide history',
                        isSelected: !hideHistory,
                        icon: const Icon(Icons.history),
                        onPressed: () =>
                            setState(() => hideHistory = !hideHistory),
                      ),
                    if (context.read<PlaylistViewModel?>() != null)
                      IconButton(
                        tooltip: 'Save queue to playlist',
                        icon: const Icon(Icons.playlist_add),
                        onPressed: () => addTracksToPlaylist(context, tracks),
                      ),
                    Text(
                      'Up next · $remaining · ${minutes ~/ 60}h ${minutes % 60}m',
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  ],
                ),
              Expanded(
                child: LibraryPanel(
                  child: tracks.isEmpty
                      ? const Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.queue_music, size: 40),
                              Text('Your queue is empty'),
                              Text('Play a song to start your queue.'),
                            ],
                          ),
                        )
                      : IndexedScroll(
                          key: ValueKey(hideHistory),
                          initialIndex: (current ?? 0) - offset,
                          count: tracks.length - offset,
                          extent: extent,
                          label: (i) => '${i + offset + 1} / ${tracks.length}',
                          builder: (controller) => ReorderableListView.builder(
                            proxyDecorator: (child, index, animation) =>
                                AnimatedBuilder(
                                  animation: animation,
                                  child: child,
                                  builder: (context, child) {
                                    final t =
                                        motionDuration(context) == Duration.zero
                                        ? 0.0
                                        : Curves.easeOut.transform(
                                            animation.value,
                                          );
                                    return Transform.scale(
                                      scale: 1 + .012 * t,
                                      child: Material(
                                        elevation: 8 * t,
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.surfaceContainerHigh,
                                        borderRadius: BorderRadius.circular(12),
                                        child: child,
                                      ),
                                    );
                                  },
                                ),
                            scrollController: controller,
                            itemExtent: extent,
                            buildDefaultDragHandles: false,
                            itemCount: tracks.length - offset,
                            onReorderItem: (a, b) =>
                                player.moveTrack(a + offset, b + offset),
                            itemBuilder: (context, row) {
                              final index = row + offset;
                              final track = tracks[index];
                              final theme = Theme.of(context);
                              return Dismissible(
                                key: ValueKey((
                                  track.path,
                                  index,
                                  player.queueChanged.value,
                                )),
                                direction: DismissDirection.endToStart,
                                background: ColoredBox(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.errorContainer,
                                  child: const Align(
                                    alignment: Alignment.centerRight,
                                    child: Icon(Icons.delete_outline),
                                  ),
                                ),
                                onDismissed: (_) => remove(index),
                                child: ListTile(
                                  // The drag overlay sits outside LibraryPanel's ListTileTheme.
                                  // Keep both sides of the subtitle animation fully resolved.
                                  subtitleTextStyle: theme.textTheme.bodyMedium!
                                      .merge(
                                        theme.listTileTheme.subtitleTextStyle,
                                      ),
                                  selected: index == current,
                                  selectedTileColor: Theme.of(context)
                                      .colorScheme
                                      .primaryContainer
                                      .withValues(alpha: .48),
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  horizontalTitleGap: 8,
                                  leading: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      ReorderableDragStartListener(
                                        index: row,
                                        child: const SizedBox(
                                          width: 36,
                                          height: 48,
                                          child: Icon(Icons.drag_handle),
                                        ),
                                      ),
                                      if (showArt &&
                                          MediaQuery.sizeOf(context).width >=
                                              360)
                                        TrackArtworkWidget(
                                          key: ValueKey(track.path),
                                          track: track,
                                          colorIndex: index,
                                          size: 40,
                                        ),
                                    ],
                                  ),
                                  title: Text(
                                    track.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  subtitle: Text(
                                    index == current
                                        ? 'Now playing · ${track.artist}'
                                        : index == (current ?? -2) + 1
                                        ? 'Up next · ${track.artist}'
                                        : track.artist,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  onTap: () => player.playAtIndex(index),
                                  trailing: IconButton(
                                    tooltip: 'Remove from queue',
                                    icon: const Icon(Icons.close),
                                    onPressed: () => remove(index),
                                  ),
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
