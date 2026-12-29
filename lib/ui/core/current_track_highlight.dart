import 'package:material_ui/material_ui.dart';
import 'package:tunomize/ui/core/ui_metrics.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/data/repositories/playback_repository.dart';
import 'package:tunomize/domain/models/track.dart';

import 'playback_motion.dart';
import 'package:tunomize/data/services/options.dart';

class CurrentTrackHighlight extends StatelessWidget {
  const CurrentTrackHighlight({
    super.key,
    required this.track,
    required this.child,
  });

  final Track track;
  final Widget child;

  static bool isCurrent(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_CurrentSong>()?.active ??
      false;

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
        return ListenableBuilder(
          listenable: active
              ? Listenable.merge([player.status, options])
              : const AlwaysStoppedAnimation(0),
          child: _CurrentSong(active: active, child: content!),
          builder: (_, child) => Semantics(
            container: active,
            explicitChildNodes: active,
            label: !active
                ? null
                : player.status.value == TrackStatus.PLAYING
                ? 'Now playing'
                : 'Current track, paused',
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: active ? 1 : 0),
              duration: motionDuration(context, 220),
              curve: Curves.easeOutCubic,
              child: child,
              builder: (_, t, content) => Stack(
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: t == 0
                          ? null
                          : LinearGradient(
                              begin: AlignmentDirectional.centerStart,
                              end: AlignmentDirectional.centerEnd,
                              colors: [
                                accent.withValues(alpha: .13 * t),
                                accent.withValues(alpha: .045 * t),
                              ],
                            ),
                      borderRadius: BorderRadius.circular(UiMetrics.rowRadius),
                    ),
                    child: content,
                  ),
                  if (t > 0 && Option.indicator.value == 1)
                    PositionedDirectional(
                      start: 0,
                      top: 10,
                      bottom: 10,
                      width: 3,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: t),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _CurrentSong extends InheritedWidget {
  const _CurrentSong({required this.active, required super.child});
  final bool active;
  @override
  bool updateShouldNotify(_CurrentSong oldWidget) => active != oldWidget.active;
}
