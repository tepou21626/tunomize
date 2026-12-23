import 'package:flutter/rendering.dart'
    show RenderShiftedBox, RenderParagraph, BoxParentData;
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
        return ClipRect(
          child: _Slide(key: ValueKey(text), child: label),
        );
      },
    );
  }
}

class _Slide extends StatefulWidget {
  const _Slide({super.key, required this.child});
  final Widget child;

  @override
  State<_Slide> createState() => _SlideState();
}

class _SlideState extends State<_Slide> with SingleTickerProviderStateMixin {
  late final controller = AnimationController(vsync: this);

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _Viewport(
    controller: controller,
    direction: Directionality.of(context),
    child: widget.child,
  );
}

class _Viewport extends SingleChildRenderObjectWidget {
  const _Viewport({
    required this.controller,
    required this.direction,
    required super.child,
  });
  final AnimationController controller;
  final TextDirection direction;

  @override
  _RenderSlide createRenderObject(BuildContext context) =>
      _RenderSlide(controller, direction);

  @override
  void updateRenderObject(BuildContext context, _RenderSlide renderObject) {
    renderObject.direction = direction;
  }
}

/// Chips, dialogs and tabs can ask for intrinsic sizes or dry baselines before
/// layout. Delegate those requests to the same Text used when sliding is off.
class _RenderSlide extends RenderShiftedBox {
  _RenderSlide(this.controller, this._direction) : super(null) {
    controller.addListener(_position);
  }
  final AnimationController controller;
  TextDirection _direction;
  double _distance = 0;

  set direction(TextDirection value) {
    if (_direction == value) return;
    _direction = value;
    markNeedsLayout();
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      child!.getDryLayout(constraints);

  @override
  void performLayout() {
    final label = child!;
    label.layout(constraints, parentUsesSize: true);
    size = label.size;
    // Preserve the normal label's footprint, even when it has several lines.
    var distance = 0.0;
    if (size.width > 0 &&
        constraints.hasBoundedWidth &&
        label is RenderParagraph &&
        label.didExceedMaxLines) {
      label.layout(
        constraints.copyWith(maxWidth: double.infinity),
        parentUsesSize: true,
      );
      distance = label.size.width - size.width;
    }
    if (distance < 1) {
      controller.stop();
      _distance = 0;
    } else if (_distance != distance) {
      _distance = distance;
      controller.duration = Duration(
        milliseconds: 2000 + (distance * 32).round(),
      );
      // Hold both ends, then restart immediately without a return trip.
      controller.repeat();
    }
    _position();
  }

  // Move only the painted text. The enclosing hover and tap target stays put.
  void _position() {
    final label = child;
    if (label == null || !hasSize || !label.hasSize) return;
    var dx = 0.0;
    if (_distance > 0) {
      final pause = 1000 / controller.duration!.inMilliseconds;
      final progress = ((controller.value - pause) / (1 - 2 * pause)).clamp(
        0.0,
        1.0,
      );
      dx =
          -_distance *
          (_direction == TextDirection.ltr ? progress : 1 - progress);
    }
    (label.parentData! as BoxParentData).offset = Offset(
      dx,
      (size.height - label.size.height) / 2,
    );
    markNeedsPaint();
  }

  @override
  void dispose() {
    controller.removeListener(_position);
    super.dispose();
  }
}
