import 'package:material_ui/material_ui.dart';
import 'ui_metrics.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/track.dart';
import '../collection/view_model/collection_view_model.dart';
import '../playlists/playlist_view_model.dart';
import '../playlists/widgets/playlists_screen.dart';

class TrackSelection extends StatefulWidget {
  const TrackSelection({super.key, required this.child});
  static bool active(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<_Scope>()
          ?.state
          .selected
          .isNotEmpty ??
      false;
  final Widget child;
  @override
  State<TrackSelection> createState() => _TrackSelectionState();
}

class _TrackSelectionState extends State<TrackSelection> {
  final selected = <String, Track>{};
  bool busy = false;
  void toggle(Track t) {
    if (busy) return;
    if (selected.isEmpty) {
      ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
    }
    setState(() {
      if (selected.remove(t.path) == null) selected[t.path] = t;
    });
  }

  Future<void> run(String action) async {
    if (busy) return;
    final tracks = selected.values.toList();
    final vm = context.read<PlaylistViewModel>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() => busy = true);
    try {
      if (action == 'add') {
        if (!await addTracksToPlaylist(context, tracks)) return;
      } else if (action == 'like') {
        await vm.likeTracks(tracks);
        messenger.showSnackBar(
          const SnackBar(content: Text('Added to Liked Songs')),
        );
      } else {
        final library = context.read<CollectionViewModel>();
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Delete selected files?'),
            content: Text(
              'Permanently delete ${tracks.length} selected audio ${tracks.length == 1 ? "file" : "files"} from this device? This cannot be undone.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Delete'),
              ),
            ],
          ),
        );
        if (confirmed != true) return;
        for (final t in tracks) {
          try {
            if (await library.deleteFile(t)) selected.remove(t.path);
          } catch (e) {
            debugPrint('Delete failed: $e');
          }
        }
        if (selected.isNotEmpty) {
          messenger.showSnackBar(
            SnackBar(
              content: Text('${selected.length} files could not be deleted.'),
            ),
          );
          return;
        }
      }
      selected.clear();
    } catch (e) {
      debugPrint('Selection action failed: $e');
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not save changes.')),
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => _Scope(
    state: this,
    child: Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        if (selected.isNotEmpty)
          Positioned(
            left: 8,
            right: 8,
            bottom: 12,
            child: SafeArea(
              top: false,
              child: Center(
                child: Material(
                  elevation: 8,
                  color: Theme.of(context).colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(32),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Clear selection',
                        onPressed: busy ? null : () => setState(selected.clear),
                        icon: const Icon(Icons.close),
                      ),
                      Text('${selected.length}'),
                      IconButton(
                        tooltip: 'Add to playlist',
                        onPressed: busy ? null : () => run('add'),
                        icon: const Icon(Icons.playlist_add),
                      ),
                      IconButton(
                        tooltip: 'Like selected songs',
                        onPressed: busy ? null : () => run('like'),
                        icon: const Icon(Icons.favorite),
                      ),
                      IconButton(
                        tooltip: 'Delete',
                        onPressed: busy ? null : () => run('delete'),
                        icon: const Icon(Icons.delete_outline),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class _Scope extends InheritedWidget {
  const _Scope({required this.state, required super.child});
  final _TrackSelectionState state;
  @override
  bool updateShouldNotify(_Scope oldWidget) => true;
}

class SelectableTrack extends StatelessWidget {
  const SelectableTrack({super.key, required this.track, required this.child});
  final Track track;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final state = context.dependOnInheritedWidgetOfExactType<_Scope>()?.state;
    if (state == null) return child;
    final active = state.selected.isNotEmpty;
    final checked = state.selected.containsKey(track.path);
    void toggle() => state.toggle(track);
    return Semantics(
      selected: active ? checked : null,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onLongPress: () {
            HapticFeedback.selectionClick();
            toggle();
          },
          onTap: active ? toggle : null,
          child: Stack(
            alignment: Alignment.centerLeft,
            children: [
              IgnorePointer(ignoring: active, child: child),
              if (active)
                Positioned.fill(
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.only(left: 18),
                      alignment: Alignment.centerLeft,
                      decoration: BoxDecoration(
                        color: checked
                            ? Theme.of(
                                context,
                              ).colorScheme.secondary.withValues(alpha: .18)
                            : null,
                        borderRadius: BorderRadius.circular(
                          UiMetrics.rowRadius,
                        ),
                      ),
                      child: CircleAvatar(
                        radius: 18,
                        child: Icon(
                          checked
                              ? Icons.check_circle
                              : Icons.radio_button_unchecked,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
