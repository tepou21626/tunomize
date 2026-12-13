import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/ui/player/player_view_model.dart';
import 'package:tunomize/ui/player/widgets/mini_player_view.dart';

class PlayerScreen extends StatelessWidget {
  const PlayerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<PlayerViewModel>(
      builder: (context, viewModel, child) {
        if (viewModel.selectedTrack.value == null) {
          return const SizedBox.shrink();
        }

        return Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
              boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 5)],
            ),
            child: const Column(
              mainAxisSize: MainAxisSize.min,
              children: [MiniPlayerView()],
            ),
          ),
        );
      },
    );
  }
}
