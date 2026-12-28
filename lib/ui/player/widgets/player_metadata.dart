import 'package:provider/provider.dart';
import 'package:tunomize/ui/core/overflow_label.dart';
import '../player_view_model.dart';
import 'package:tunomize/data/services/options.dart';
import 'package:tunomize/ui/core/album_accent.dart';
import 'package:tunomize/ui/core/player_hover.dart';
import 'dart:typed_data';
import 'package:tunomize/ui/core/playback_motion.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/core/desktop_hover.dart';
import 'package:tunomize/ui/core/edit_track_dialog_widget.dart';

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
    this.popOnHover = false,
  });
  final bool popOnHover;
  final Track track;
  final Uint8List? cover;
  final double size;

  @override
  Widget build(BuildContext context) {
    const placeholder = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF7156E8), Color(0xFFE58BAE)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Center(child: Icon(Icons.graphic_eq_rounded, color: Colors.white)),
    );
    final artwork = HeroMode(
      enabled: motionDuration(context) != Duration.zero,
      child: Hero(
        tag: ('playing-cover', track.path),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(Option.corners.value / 2),
          child: SizedBox.square(
            dimension: size,
            child: AnimatedSwitcher(
              duration: motionDuration(context),
              child: cover == null || cover!.isEmpty
                  ? placeholder
                  : Image.memory(
                      cover!,
                      key: ObjectKey(cover),
                      cacheWidth:
                          (size * MediaQuery.devicePixelRatioOf(context))
                              .ceil(),
                      width: size,
                      height: size,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => placeholder,
                    ),
            ),
          ),
        ),
      ),
    );
    void edit() => editPlayerTrack(context, track);
    if (popOnHover) {
      return TrackCoverButton(onTap: edit, child: artwork);
    }
    return Tooltip(
      message: 'Edit track',
      child: InkWell(
        hoverColor: Colors.transparent,
        mouseCursor: windowsClickCursor,
        borderRadius: BorderRadius.circular(Option.corners.value / 2),
        onTap: edit,
        child: DesktopHover(radius: 14, child: artwork),
      ),
    );
  }
}

class TrackCoverButton extends StatefulWidget {
  const TrackCoverButton({super.key, required this.onTap, required this.child});
  final VoidCallback onTap;
  final Widget child;

  @override
  State<TrackCoverButton> createState() => _TrackCoverButtonState();
}

class _TrackCoverButtonState extends State<TrackCoverButton> {
  bool hovered = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Edit track',
      button: true,
      child: InkWell(
        mouseCursor: SystemMouseCursors.click,
        onTap: widget.onTap,
        onHover: (value) => setState(() => hovered = value),
        hoverColor: Colors.transparent,
        borderRadius: BorderRadius.circular(Option.corners.value / 2),
        child: CoverPop(hovered: hovered, child: widget.child),
      ),
    );
  }
}

class PlayerSongTitle extends StatelessWidget {
  const PlayerSongTitle(this.track, {super.key, this.style, this.onTap});

  final Track track;
  final TextStyle? style;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final clip = context.select<PlayerViewModel, bool>(
      (player) => player.isClip,
    );
    if (!clip && onTap == null) {
      return OverflowLabel(
        track.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    }
    final link = PlayerLink(
      track.title,
      style: style,
      popOnHover: Theme.of(context).platform == TargetPlatform.windows,
      onTap: clip ? context.read<PlayerViewModel>().continueSong : onTap,
    );
    return clip ? Tooltip(message: 'Continue full song', child: link) : link;
  }
}

class PlayerLink extends StatefulWidget {
  const PlayerLink(
    this.label, {
    super.key,
    required this.onTap,
    this.style,
    this.albumTrack,
    this.popOnHover = false,
  });
  final bool popOnHover;
  final Track? albumTrack;
  final String label;
  final VoidCallback? onTap;
  final TextStyle? style;

  @override
  State<PlayerLink> createState() => _PlayerLinkState();
}

class _PlayerLinkState extends State<PlayerLink> {
  bool hovered = false;

  @override
  Widget build(BuildContext context) {
    final active = hovered && widget.onTap != null;
    final pop = widget.popOnHover && widget.onTap != null;
    final label = AnimatedLinkLabel(
      widget.label,
      active: active,
      pop: pop,
      textStyle: widget.style,
    );
    return InkWell(
      mouseCursor: pop ? SystemMouseCursors.click : windowsClickCursor,
      onTap: widget.onTap,
      hoverColor: Colors.transparent,
      borderRadius: BorderRadius.circular(5),
      onHover: (value) => setState(() => hovered = value),
      child: widget.albumTrack == null
          ? label
          : AlbumAccent(track: widget.albumTrack, active: active, child: label),
    );
  }
}
