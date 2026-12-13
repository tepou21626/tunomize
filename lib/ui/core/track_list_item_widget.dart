import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/track.dart';

import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'package:tunomize/ui/core/edit_track_dialog_widget.dart';
import 'package:tunomize/ui/core/track_info_widget.dart';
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

  void _showTrackPopup(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;

    showDialog(
      context: context,
      builder: (ctx) {
        return Consumer<CollectionViewModel>(
          builder: (context, viewModel, build) {
            final track = viewModel.tracks[widget.trackIndex];
            return AlertDialog(
              title: Text(track.title),
              content: SizedBox(
                width: screenWidth * 0.7, // 👈 at least 70% of screen width
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [TrackInfoWidget(oldTrack: track, newTrack: track)],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    // onClickSave(viewModel).then((res) { if (res) Navigator.pop(ctx); });
                  },
                  child: const Text("Save"),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text("Close"),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<CollectionViewModel>(
      builder: (context, viewModel, build) {
        Track track = viewModel.tracks[widget.trackIndex];
        final coverColors = _coverColors[widget.trackIndex % _coverColors.length];

        return MouseRegion(
          onEnter: (_) => setState(() => _isHovering = true),
          onExit: (_) => setState(() => _isHovering = false),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            margin: const EdgeInsets.symmetric(vertical: 5),
            decoration: BoxDecoration(
              color: _isHovering ? const Color(0xFFEFEAFF) : Colors.white,
              borderRadius: BorderRadius.circular(18),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x0C30215F),
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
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
                  style: TextStyle(color: Colors.blueGrey.shade500),
                ),
              ),
              onTap: () => viewModel.selectTrack(widget.trackIndex),
              trailing: Builder(
                builder: (outerContext) => PopupMenuButton<String>(
                  icon: Icon(
                    Icons.more_horiz_rounded,
                    color: _isHovering
                        ? Theme.of(context).colorScheme.primary
                        : Colors.blueGrey.shade400,
                  ),
                  onSelected: (value) {
                    if (value == 'edit') _showTrackPopup(outerContext);
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: 'edit', child: Text('Edit details')),
                    PopupMenuItem(value: 'delete', child: Text('Delete')),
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
