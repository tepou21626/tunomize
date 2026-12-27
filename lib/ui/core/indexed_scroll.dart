import 'package:tunomize/ui/core/overflow_label.dart';
import 'package:tunomize/data/services/options.dart';
import 'package:tunomize/ui/core/desktop_hover.dart';
import 'package:material_ui/material_ui.dart';
import 'playback_motion.dart';

String titleInitial(String title) {
  final key = sortKey(title);
  return key.isEmpty ? '#' : key.characters.first.toUpperCase();
}

class IndexedScroll extends StatefulWidget {
  const IndexedScroll({
    super.key,
    required this.extent,
    required this.count,
    required this.label,
    this.leadingExtent,
    this.initialIndex,
    this.alphabet = false,
    required this.builder,
  });
  final bool alphabet;
  final int? initialIndex;
  final double extent;
  final double Function()? leadingExtent;
  final int count;
  final String Function(int) label;
  final Widget Function(ScrollController) builder;
  @override
  State<IndexedScroll> createState() => _IndexedScrollState();
}

class _IndexedScrollState extends State<IndexedScroll> {
  late final controller = ScrollController(
    initialScrollOffset: (widget.initialIndex ?? 0) * widget.extent,
    keepScrollOffset: widget.initialIndex == null,
  );
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final letters = <String, int>{};
    if (widget.alphabet && widget.count >= 50) {
      for (var i = 0; i < widget.count; i++) {
        letters.putIfAbsent(widget.label(i), () => i);
      }
    }
    final entries = letters.entries.toList();
    return Stack(
      fit: StackFit.expand,
      children: [
        Padding(
          padding: EdgeInsets.only(
            right: entries.isEmpty ? 0 : 26,
            top: entries.isEmpty ? 0 : 24,
          ),
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(
              context,
            ).copyWith(scrollbars: false),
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
        ),
        if (entries.isNotEmpty) ...[
          Positioned(
            top: 0,
            left: 20,
            child: ListenableBuilder(
              listenable: controller,
              builder: (_, _) => Text(
                widget.label(
                  ((controller.hasClients ? controller.offset : 0) /
                          widget.extent)
                      .floor()
                      .clamp(0, widget.count - 1),
                ),
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
          ),
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            width: 26,
            child: LayoutBuilder(
              builder: (_, box) {
                void jump(double y) {
                  if (box.maxHeight <= 0 || !controller.hasClients) return;
                  final entry =
                      entries[(y / box.maxHeight * entries.length)
                          .floor()
                          .clamp(0, entries.length - 1)];
                  controller.jumpTo(
                    (entry.value * widget.extent).clamp(
                      0,
                      controller.position.maxScrollExtent,
                    ),
                  );
                }

                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (d) => jump(d.localPosition.dy),
                  onVerticalDragUpdate: (d) => jump(d.localPosition.dy),
                  child: Column(
                    children: [
                      for (final entry in entries)
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              entry.key,
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
        Positioned.fill(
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
                // RawScrollbar insets its track by the system padding.
                final padding = MediaQuery.paddingOf(context);
                final height = pos.viewportDimension - padding.vertical;
                if (height <= 0) return const SizedBox.shrink();
                final range = pos.maxScrollExtent - pos.minScrollExtent;
                final fraction = ((pos.pixels - pos.minScrollExtent) / range)
                    .clamp(0.0, 1.0);
                final visible =
                    (pos.extentInside - padding.vertical) / (height + range);
                final thumb = (height * visible).clamp(
                  height < 36 ? height : 36.0,
                  height,
                );
                final center = thumb / 2 + fraction * (height - thumb);
                const markerSize = 56.0;
                final markerCenter = height <= markerSize
                    ? height / 2
                    : center.clamp(markerSize / 2, height - markerSize / 2);
                final rtl = Directionality.of(context) == TextDirection.rtl;
                final colors = Theme.of(context).colorScheme;
                return Padding(
                  padding: padding,
                  child: Align(
                    alignment: AlignmentDirectional(
                      1,
                      height <= markerSize
                          ? 0
                          : (2 * markerCenter - height) / (height - markerSize),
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
                                      child: OverflowLabel(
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
                              // Overlap the rounded marker and meet the thumb
                              // even when the marker stops at a viewport edge.
                              Transform.translate(
                                offset: Offset(
                                  rtl ? 4 : -4,
                                  center - markerCenter,
                                ),
                                child: Container(
                                  width: 35,
                                  height: 4,
                                  color: colors.primary,
                                ),
                              ),
                            ],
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
}
