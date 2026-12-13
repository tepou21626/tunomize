import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'package:tunomize/ui/core/track_info_widget.dart';

class TrackTitleWidget extends StatefulWidget {
  TrackTitleWidget({super.key, required this.track}) : newTrack = track.clone();

  final Track track;
  final Track newTrack;

  @override
  State<TrackTitleWidget> createState() => _TrackTitleWidgetState();
}

class _TrackTitleWidgetState extends State<TrackTitleWidget> {
  bool _isHovering = false;

  @override
  void initState() {
    super.initState();
  }

  Future<bool> onClickSave(CollectionViewModel viewModel) {
    return viewModel.editTrack(widget.track, widget.newTrack);
  }

  void _showTrackPopup(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;

    showDialog(
      context: context,
      builder: (ctx) {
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
                    onClickSave(viewModel).then((res) { if (res) Navigator.pop(ctx); });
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
    final defaultStyle = Theme.of(context).textTheme.titleMedium;
    final hoverStyle = defaultStyle?.copyWith(
      color: Colors.blueAccent,
      decoration: TextDecoration.underline,
    );

    return GestureDetector(
      onTap: () => _showTrackPopup(context),
      behavior: HitTestBehavior.deferToChild,
      child: Align(
        alignment: Alignment.centerLeft,
        widthFactor: 1.0, // shrink-wrap horizontally
        child: MouseRegion(
          onEnter: (_) => setState(() => _isHovering = true),
          onExit: (_) => setState(() => _isHovering = false),
          cursor: SystemMouseCursors.click,
          child: Text(
            widget.track.title,
            style: _isHovering ? hoverStyle : defaultStyle,
          ),
        ),
      ),
    );
  }
}
