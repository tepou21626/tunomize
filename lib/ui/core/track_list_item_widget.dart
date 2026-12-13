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

        return MouseRegion(
          onEnter: (_) => setState(() => _isHovering = true),
          onExit: (_) => setState(() => _isHovering = false),
          child: ListTile(
            title: TrackTitleWidget(track: track),
            subtitle: Text(track.artist),
            onTap: () => viewModel.selectTrack(widget.trackIndex),
            trailing: _isHovering
                ? Builder(
                    builder: (outerContext) {
                      return PopupMenuButton<String>(
                        icon: const Icon(Icons.more_vert),
                        onSelected: (value) {
                          print(value);
                          switch (value) {
                            case 'edit':
                              print("ASdfasd");
                              _showTrackPopup(outerContext);

                              break;
                          }
                        },
                        itemBuilder: (context) => [
                          PopupMenuItem<String>(
                            value: 'edit',
                            child: Text('Edit'),
                          ),
                          PopupMenuItem<String>(
                            value: 'delete',
                            child: Text('Delete'),
                          ),
                          PopupMenuItem<String>(
                            value: 'details',
                            child: Text('Details'),
                          ),
                        ],
                      );
                    },
                  )
                : null,
          ),
        );
      },
    );
  }
}
