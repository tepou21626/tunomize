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
  double? scrollRange;

  static double thumbLength(double height, double range) =>
      (height * height / (height + range)).clamp(
        height < 36 ? height : 36.0,
        height,
      );

  late final ScrollController controller = ScrollController(
    initialScrollOffset: (widget.initialIndex ?? 0) * widget.extent,
    keepScrollOffset: widget.initialIndex == null,
    onAttach: (_) {
      // A replacement list can attach before the old list is disposed.
      // Refresh even when both lists have identical scroll metrics.
      if (controller.positions.length > 1) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() {});
        });
      }
    },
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
    final top = entries.isEmpty ? 0.0 : 24.0;
    final right = entries.isEmpty ? 0.0 : 26.0;
    final padding = MediaQuery.paddingOf(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        Padding(
          padding: EdgeInsets.only(right: right, top: top),
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(
              context,
            ).copyWith(scrollbars: false),
            child: NotificationListener<ScrollMetricsNotification>(
              onNotification: (notification) {
                final m = notification.metrics;
                final range = m.maxScrollExtent - m.minScrollExtent;
                if (notification.depth == 0 && scrollRange != range) {
                  setState(() => scrollRange = range);
                }
                return false;
              },
              child: RawScrollbar(
                mouseCursor: windowsClickCursor,
                thumbColor: Theme.of(
                  context,
                ).colorScheme.onSurfaceVariant.withValues(alpha: .38),
                minThumbLength: 36,
                controller: controller,
                thumbVisibility: true,
                interactive: true,
                thickness: 5,
                radius: const Radius.circular(8),
                child: widget.builder(controller),
              ),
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
                  ((controller.positions.length == 1 ? controller.offset : 0) /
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
            top: top + padding.top,
            bottom: padding.bottom,
            width: 26,
            child: LayoutBuilder(
              builder: (context, box) {
                final spacing = MediaQuery.textScalerOf(context).scale(14) + 10;
                final height = box.maxHeight;
                final range = scrollRange;
                if (height <= 0 || range == null || range <= 0) {
                  return const SizedBox.shrink();
                }
                final thumb = thumbLength(height, range);
                final offsets = [
                  for (final entry in entries)
                    (entry.value * widget.extent).clamp(0.0, range),
                ];
                final centers = [
                  for (final offset in offsets)
                    thumb / 2 + offset / range * (height - thumb),
                ];
                // Leave room for the last initial without shifting section starts.
                final shown = <int>[0];
                for (var i = 1; i < centers.length; i++) {
                  if (centers[i] - centers[shown.last] >= spacing &&
                      (i == centers.length - 1 ||
                          centers.last - centers[i] >= spacing)) {
                    shown.add(i);
                  }
                }
                final style = Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                );

                void jump(double y) {
                  if (!controller.hasClients) return;
                  var nearest = 0;
                  for (var i = 1; i < centers.length; i++) {
                    if ((centers[i] - y).abs() < (centers[nearest] - y).abs()) {
                      nearest = i;
                    }
                  }
                  controller.jumpTo(offsets[nearest]);
                }

                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (d) => jump(d.localPosition.dy),
                  onVerticalDragUpdate: (d) => jump(d.localPosition.dy),
                  child: Stack(
                    children: [
                      for (final i in shown)
                        Positioned(
                          top: centers[i] - spacing / 2,
                          height: spacing,
                          left: 0,
                          right: 0,
                          child: Center(
                            child: Text(
                              entries[i].key,
                              style: style,
                              maxLines: 1,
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
          top: top,
          right: right,
          child: IgnorePointer(
            child: ListenableBuilder(
              listenable: controller,
              builder: (context, _) {
                if (controller.positions.length != 1 || widget.count == 0) {
                  return const SizedBox.shrink();
                }
                final pos = controller.position;
                if (!pos.hasContentDimensions || pos.maxScrollExtent <= 0) {
                  return const SizedBox.shrink();
                }
                // RawScrollbar insets its track by the system padding.

                final height = pos.viewportDimension - padding.vertical;
                if (height <= 0) return const SizedBox.shrink();
                final range = pos.maxScrollExtent - pos.minScrollExtent;
                final fraction = ((pos.pixels - pos.minScrollExtent) / range)
                    .clamp(0.0, 1.0);
                final thumb = thumbLength(height, range);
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
