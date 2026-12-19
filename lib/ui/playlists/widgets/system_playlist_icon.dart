import 'package:material_ui/material_ui.dart';
import 'package:tunomize/domain/models/playlist.dart';

class SystemPlaylistIcon extends StatelessWidget {
  const SystemPlaylistIcon(this.playlist, {super.key, this.compact = false});

  final Playlist playlist;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final (glyph, start, end, light) = playlist.isLikedSongs
        ? (
            Icons.favorite_rounded,
            const Color(0xffdb3971),
            const Color(0xff9e205e),
            const Color(0xffff91b6),
          )
        : playlist.isMostPlayed
        ? (
            Icons.equalizer_rounded,
            const Color(0xff8760ee),
            const Color(0xff5032b5),
            const Color(0xffbda5ff),
          )
        : (
            Icons.schedule_rounded,
            const Color(0xff08968e),
            const Color(0xff126189),
            const Color(0xff64ddd1),
          );

    if (compact) {
      return Icon(
        glyph,
        size: 18,
        color: Theme.of(context).brightness == Brightness.dark ? light : end,
      );
    }
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [start, end],
        ),
      ),
      child: Icon(glyph, size: 25, color: Colors.white),
    );
  }
}
