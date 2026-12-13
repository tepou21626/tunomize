import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'package:tunomize/ui/core/track_info_widget.dart';

class EditTrackDialogWidget extends StatefulWidget {
  EditTrackDialogWidget({super.key, required this.track})
    : newTrack = track.clone();

  final Track track;
  final Track newTrack;

  @override
  State<EditTrackDialogWidget> createState() => _EditTrackDialogWidgetState();
}

class _EditTrackDialogWidgetState extends State<EditTrackDialogWidget> {
  @override
  void initState() {
    super.initState();
  }

  Future<bool> onClickSave(CollectionViewModel viewModel) {
    return viewModel.editTrack(widget.track, widget.newTrack);
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;

    return Consumer<CollectionViewModel>(
      builder: (context, viewModel, build) {
        return AlertDialog(
          title: Text(widget.track.title),
          content: SizedBox(
            width: screenWidth * 0.7, // 👈 at least 70% of screen width
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TrackInfoWidget(
                  oldTrack: widget.track,
                  newTrack: widget.newTrack,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                onClickSave(viewModel).then((res) {
                  if (res) Navigator.pop(context);
                });
              },
              child: const Text("Save"),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text("Close"),
            ),
          ],
        );
      },
    );
  }
}
