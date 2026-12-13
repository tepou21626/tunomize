import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';
import 'package:tunomize/ui/core/track_list_item_widget.dart';

class TrackListView extends StatelessWidget {
  const TrackListView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Consumer<CollectionViewModel>(
        builder: (context, viewModel, build) {
          return ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            itemCount: viewModel.tracks.length,
            itemBuilder: (context, index) {
              return TrackListItemWidget(trackIndex: index);
            },
          );
        },
      ),
    );
  }
}
