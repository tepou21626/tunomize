import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/core/desktop_hover.dart';
import 'package:tunomize/ui/core/edit_track_dialog_widget.dart';
import 'package:tunomize/ui/core/playback_motion.dart';

void editPlayerTrack(BuildContext context, Track track) {
  showDialog<void>(
    context: context,
    builder: (_) => EditTrackDialogWidget(track: track),
  );
}

class PlayerCover extends StatelessWidget {
  const PlayerCover({
    super.key,
    required this.track,
    required this.cover,
    required this.size,
  });
  final Track track;
  final Uint8List? cover;
  final double size;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'Edit track',
    child: InkWell(
      mouseCursor: windowsClickCursor,
      borderRadius: BorderRadius.circular(14),
      onTap: () => editPlayerTrack(context, track),
      child: DesktopHover(
        radius: 14,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: SizedBox.square(
            dimension: size,
            child: AnimatedSwitcher(
              duration: motionDuration(context),
              child: cover == null
                  ? const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Color(0xFF7156E8), Color(0xFFE58BAE)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                      ),
                      child: Center(
                        child: Icon(
                          Icons.graphic_eq_rounded,
                          color: Colors.white,
                        ),
                      ),
                    )
                  : Image.memory(
                      cover!,
                      key: ObjectKey(cover),
                      width: size,
                      height: size,
                      fit: BoxFit.cover,
                    ),
            ),
          ),
        ),
      ),
    ),
  );
}

class PlayerLink extends StatefulWidget {
  const PlayerLink(this.label, {super.key, required this.onTap, this.style});
  final String label;
  final VoidCallback onTap;
  final TextStyle? style;

  @override
  State<PlayerLink> createState() => _PlayerLinkState();
}

class _PlayerLinkState extends State<PlayerLink> {
  bool hovered = false;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final style = DefaultTextStyle.of(context).style.merge(widget.style);
    return InkWell(
      mouseCursor: windowsClickCursor,
      onTap: widget.onTap,
      borderRadius: BorderRadius.circular(5),
      onHover: (value) => setState(() => hovered = value),
      child: AnimatedDefaultTextStyle(
        duration: motionDuration(context, 130),
        style: style.copyWith(
          color: hovered ? accent : style.color,
          decoration: TextDecoration.underline,
          decorationColor: accent.withValues(alpha: hovered ? .85 : 0),
        ),
        child: Text(widget.label, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    );
  }
}
