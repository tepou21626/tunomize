import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/data/services/studio_preview.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/core/playback_motion.dart';
import 'package:tunomize/ui/player/player_view_model.dart';

import 'package:tunomize/data/services/options.dart';

/// Keeps the header, drawer and page background in sync with the active player.
class MusicCanvas extends StatelessWidget {
  const MusicCanvas({
    super.key,
    this.preview,
    required this.period,
    required this.painter,
  });
  final StudioPreview? preview;
  final Duration period;
  final CustomPainter Function(Animation<double>) painter;
  @override
  Widget build(BuildContext context) {
    final status = context.select(
      (PlayerViewModel player) => player.selectedTrackStatus,
    );
    return IgnorePointer(
      child: ListenableBuilder(
        listenable: Listenable.merge([status, preview, options]),
        builder: (context, _) => PlaybackCanvas(
          key: ValueKey(Option.motion.value),
          playing:
              status.value == TrackStatus.PLAYING || (preview?.active ?? false),
          period: period,
          painter: painter,
        ),
      ),
    );
  }
}
