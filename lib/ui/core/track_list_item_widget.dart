import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'package:tunomize/ui/core/edit_track_dialog_widget.dart';
import 'package:tunomize/ui/core/artist_edit_action_widget.dart';
import 'package:tunomize/ui/core/track_title_widget.dart';

class TrackListItemWidget extends StatefulWidget {
  const TrackListItemWidget({super.key, required this.trackIndex});

  final int trackIndex;

  @override
  State<TrackListItemWidget> createState() => _TrackListItemWidgetState();
}

class _TrackListItemWidgetState extends State<TrackListItemWidget> {
  bool _isHovering = false;

  static const _coverColors = [
    [Color(0xFF7156E8), Color(0xFFB17BEA)],
    [Color(0xFF12A89E), Color(0xFF6ED3B5)],
    [Color(0xFFFF855E), Color(0xFFFFC16F)],
    [Color(0xFF4888D8), Color(0xFF73C8D2)],
  ];

  void _editTrack(BuildContext context, Track track) {
    showDialog<void>(
      context: context,
      builder: (_) => EditTrackDialogWidget(track: track),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<CollectionViewModel>(
      builder: (context, viewModel, _) {
        final track = viewModel.tracks[widget.trackIndex];
        final colors = Theme.of(context).colorScheme;
        final coverColors = _coverColors[widget.trackIndex % _coverColors.length];
        return MouseRegion(
          onEnter: (_) => setState(() => _isHovering = true),
          onExit: (_) => setState(() => _isHovering = false),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            margin: const EdgeInsets.symmetric(vertical: 5),
            child: Material(
              color: _isHovering ? colors.primaryContainer : colors.surface,
              borderRadius: BorderRadius.circular(18),
              elevation: 1,
              shadowColor: const Color(0x0C30215F),
              child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 5,
              ),
              leading: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: coverColors),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: const Icon(Icons.music_note_rounded, color: Colors.white),
              ),
              title: TrackTitleWidget(track: track),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  track.artist,
                  style: TextStyle(color: colors.onSurfaceVariant),
                ),
              ),
              onTap: () => viewModel.selectTrack(widget.trackIndex),
              trailing: PopupMenuButton<String>(
                tooltip: 'Track options',
                icon: Icon(
                  Icons.more_horiz_rounded,
                  color: _isHovering
                      ? Theme.of(context).colorScheme.primary
                      : colors.onSurfaceVariant,
                ),
                onSelected: (value) {
                  if (value == 'edit') _editTrack(context, track);
                  if (value == 'edit_artist') {
                    final artist = viewModel.artistByName(track.artist);
                    if (artist != null) showArtistEditDialog(context, artist);
                  }
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(value: 'edit', child: Text('Edit details')),
                  PopupMenuItem(value: 'edit_artist', child: Text('Edit artist')),
                ],
              ),
              ),
            ),
          ),
        );
      },
    );
  }
}
