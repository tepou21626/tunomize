import 'package:material_ui/material_ui.dart';
import 'package:tunomize/ui/core/ui_metrics.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/data/repositories/playback_repository.dart';
import 'package:tunomize/domain/models/track.dart';

class CurrentTrackHighlight extends StatelessWidget {
  const CurrentTrackHighlight({
    super.key,
    required this.track,
    required this.child,
  });

  final Track track;
  final Widget child;

  static bool isCurrent(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_CurrentSong>() != null;

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlaybackRepository?>();
    final current = player?.currentTrack;
    if (player == null || current == null) return child;
    final accent = Theme.of(context).colorScheme.primary;
    return ValueListenableBuilder<Track?>(
      valueListenable: current,
      child: Material(type: MaterialType.transparency, child: child),
      builder: (_, song, content) {
        final active = song?.path == track.path;
        if (!active) return content!;
        return ValueListenableBuilder<TrackStatus>(
          valueListenable: player.status,
          child: _CurrentSong(child: content!),
          builder: (_, status, child) => Semantics(
            container: true,
            explicitChildNodes: true,
            label: status == TrackStatus.PLAYING
                ? 'Now playing'
                : 'Current track, paused',
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: .09),
                borderRadius: BorderRadius.circular(UiMetrics.rowRadius),
              ),
              child: child,
            ),
          ),
        );
      },
    );
  }
}

class _CurrentSong extends InheritedWidget {
  const _CurrentSong({required super.child});
  @override
  bool updateShouldNotify(_CurrentSong oldWidget) => false;
}
