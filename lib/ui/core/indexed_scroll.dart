import 'package:tunomize/ui/core/desktop_hover.dart';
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
    this.leadingExtent,
    required this.builder,
  });
  final double extent;
  final double Function()? leadingExtent;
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
          mouseCursor: windowsClickCursor,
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
              const markerSize = 56.0;
              final colors = Theme.of(context).colorScheme;
              return Align(
                alignment: Alignment(
                  1,
                  height <= markerSize
                      ? 0
                      : ((2 * center - height) / (height - markerSize)).clamp(
                          -1.0,
                          1.0,
                        ),
                ),
                child: SizedBox(
                  height: markerSize,
                  child: ValueListenableBuilder(
                    valueListenable: pos.isScrollingNotifier,
                    builder: (_, active, _) => AnimatedOpacity(
                      duration: motionDuration(context, 140),
                      opacity: active ? 1 : 0,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Material(
                              elevation: 4,
                              color: colors.primary,
                              shape: const StadiumBorder(),
                              child: Container(
                                constraints: const BoxConstraints(
                                  minWidth: markerSize,
                                ),
                                height: markerSize,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
                                child: Center(
                                  widthFactor: 1,
                                  child: Text(
                                    widget.label(
                                      ((pos.pixels -
                                                  (widget.leadingExtent
                                                          ?.call() ??
                                                      0)) /
                                              widget.extent)
                                          .floor()
                                          .clamp(0, widget.count - 1),
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 24,
                                      fontWeight: FontWeight.w600,
                                      color: colors.onPrimary,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Container(
                            width: 28,
                            height: 4,
                            color: colors.primary,
                          ),
                        ],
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
