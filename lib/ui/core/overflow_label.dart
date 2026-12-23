import 'package:flutter/rendering.dart' show OverflowBoxFit;
import 'package:material_ui/material_ui.dart';
import 'package:tunomize/data/services/options.dart';

class OverflowLabel extends StatelessWidget {
  const OverflowLabel(
    this.text, {
    super.key,
    this.style,
    this.maxLines = 1,
    this.overflow = TextOverflow.ellipsis,
    this.textAlign,
  });
  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final label = Text(
      text,
      style: style,
      maxLines: maxLines,
      overflow: overflow,
      textAlign: textAlign,
    );
    return ListenableBuilder(
      listenable: options,
      builder: (context, _) {
        if (!Option.slideText.enabled ||
            overflow != TextOverflow.ellipsis ||
            MediaQuery.disableAnimationsOf(context)) {
          return label;
        }
        return LayoutBuilder(
          builder: (context, box) {
            if (!box.hasBoundedWidth || box.maxWidth == 0) return label;
            final direction = Directionality.of(context);
            final painter = TextPainter(
              text: TextSpan(
                text: text,
                style: DefaultTextStyle.of(context).style.merge(style),
              ),
              textDirection: direction,
              textScaler: MediaQuery.textScalerOf(context),
              maxLines: maxLines,
              ellipsis: '…',
            )..layout(maxWidth: box.maxWidth);
            final distance = painter.maxIntrinsicWidth - box.maxWidth;
            final slides = painter.didExceedMaxLines && distance >= 1;
            painter.dispose();
            if (!slides) return label;
            return ClipRect(
              child: OverflowBox(
                alignment: AlignmentDirectional.centerStart,
                maxWidth: double.infinity,
                fit: OverflowBoxFit.deferToChild,
                child: _Slide(
                  key: ValueKey((text, distance)),
                  distance: direction == TextDirection.ltr
                      ? -distance
                      : distance,
                  child: Text(text, style: style, maxLines: 1, softWrap: false),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _Slide extends StatefulWidget {
  const _Slide({super.key, required this.distance, required this.child});
  final double distance;
  final Widget child;
  @override
  State<_Slide> createState() => _SlideState();
}

class _SlideState extends State<_Slide> with SingleTickerProviderStateMixin {
  late final controller = AnimationController(
    vsync: this,
    duration: Duration(
      milliseconds: 2000 + (widget.distance.abs() * 32).round(),
    ),
  )..repeat(reverse: true);
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    child: widget.child,
    builder: (context, child) {
      final pause = 1000 / controller.duration!.inMilliseconds;
      final progress = ((controller.value - pause) / (1 - 2 * pause)).clamp(
        0.0,
        1.0,
      );
      return Transform.translate(
        offset: Offset(widget.distance * progress, 0),
        child: child,
      );
    },
  );
}
