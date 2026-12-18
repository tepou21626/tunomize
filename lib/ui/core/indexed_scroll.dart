import 'package:material_ui/material_ui.dart';
import 'playback_motion.dart';

String titleInitial(String title) =>
    title.trim().isEmpty ? '#' : title.trim().characters.first.toUpperCase();

class IndexedScroll extends StatefulWidget {
  const IndexedScroll({
    super.key,
    required this.extent,
    required this.count,
    required this.label,
    required this.builder,
  });
  final double extent;
  final int count;
  final String Function(int) label;
  final Widget Function(ScrollController) builder;
  @override
  State<IndexedScroll> createState() => _IndexedScrollState();
}

class _IndexedScrollState extends State<IndexedScroll> {
  final controller = ScrollController();
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: Scrollbar(
          controller: controller,
          thumbVisibility: true,
          interactive: true,
          thickness: 9,
          radius: const Radius.circular(8),
          child: widget.builder(controller),
        ),
      ),
      Positioned(
        top: 12,
        right: 22,
        child: IgnorePointer(
          child: ListenableBuilder(
            listenable: controller,
            builder: (context, _) {
              if (!controller.hasClients || widget.count == 0) {
                return const SizedBox.shrink();
              }
              final pos = controller.position;
              return ValueListenableBuilder(
                valueListenable: pos.isScrollingNotifier,
                builder: (_, active, _) => AnimatedOpacity(
                  duration: motionDuration(context, 140),
                  opacity: active ? 1 : 0,
                  child: Material(
                    elevation: 4,
                    color: Theme.of(context).colorScheme.primary,
                    borderRadius: BorderRadius.circular(16),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      child: Text(
                        widget.label(
                          (pos.pixels / widget.extent).floor().clamp(
                            0,
                            widget.count - 1,
                          ),
                        ),
                        style: TextStyle(
                          fontSize: 19,
                          color: Theme.of(context).colorScheme.onPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    ],
  );
}
