import 'outline_sweep.dart';
import 'package:material_ui/material_ui.dart';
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

  @override
  Widget build(BuildContext context) {
    final current = context.watch<PlaybackRepository?>()?.currentTrack;
    if (current == null) return child;
    final accent = Theme.of(context).colorScheme.primary;
    return ValueListenableBuilder<Track?>(
      valueListenable: current,
      child: Material(type: MaterialType.transparency, child: child),
      builder: (_, song, content) {
        final active = song?.path == track.path;
        return OutlineSweep(
          active: active,
          radius: 18,
          width: 2,
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: active
                ? BoxDecoration(
                    color: accent.withValues(alpha: 0.10),
                    border: Border.all(color: accent, width: 2),
                    borderRadius: BorderRadius.circular(18),
                  )
                : const BoxDecoration(),
            child: content,
          ),
        );
      },
    );
  }
}
