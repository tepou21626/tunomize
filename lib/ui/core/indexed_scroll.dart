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
        child: RawScrollbar(
          thumbColor: Theme.of(context).colorScheme.primary,
          minThumbLength: 36,
          controller: controller,
          thumbVisibility: true,
          interactive: true,
          thickness: 9,
          radius: const Radius.circular(8),
          child: widget.builder(controller),
        ),
      ),
      Positioned(
        top: 0,
        bottom: 0,
        left: 0,
        right: 7,
        child: IgnorePointer(
          child: ListenableBuilder(
            listenable: controller,
            builder: (context, _) {
              if (!controller.hasClients || widget.count == 0) {
                return const SizedBox.shrink();
              }
              final pos = controller.position;
              if (!pos.hasContentDimensions || pos.maxScrollExtent <= 0) {
                return const SizedBox.shrink();
              }
              final fraction = (pos.pixels / pos.maxScrollExtent).clamp(
                0.0,
                1.0,
              );
              final height = pos.viewportDimension;
              final thumb = (height * height / (height + pos.maxScrollExtent))
                  .clamp(36.0, height < 36 ? 36.0 : height);
              final center = thumb / 2 + fraction * (height - thumb);
              return Align(
                alignment: Alignment(
                  1,
                  height <= 44
                      ? 0
                      : ((center - 22) / (height - 44) * 2 - 1).clamp(
                          -1.0,
                          1.0,
                        ),
                ),
                child: SizedBox(
                  height: 44,
                  child: ValueListenableBuilder(
                    valueListenable: pos.isScrollingNotifier,
                    builder: (_, active, _) => AnimatedOpacity(
                      duration: motionDuration(context, 140),
                      opacity: active ? 1 : 0,
                      child: Material(
                        elevation: 4,
                        color: Theme.of(context).colorScheme.primary,
                        borderRadius: const BorderRadius.horizontal(
                          left: Radius.circular(22),
                          right: Radius.circular(4),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 7,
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
