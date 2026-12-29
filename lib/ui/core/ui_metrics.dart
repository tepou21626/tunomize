import 'package:material_ui/material_ui.dart';
import 'package:tunomize/data/services/options.dart';

abstract final class UiMetrics {
  static const gap = 8.0;
  static const inset = 16.0;
  static const sectionGap = 24.0;
  static const dialogRadius = 28.0;
  static const playerRadius = 22.0;
  static const rowRadius = 12.0;
  static const songTitle = TextStyle(fontSize: 16, fontWeight: FontWeight.w600);
  static const heading = TextStyle(fontSize: 20, fontWeight: FontWeight.w700);
  static double get artwork => 48.0 + Option.density.value * 6;

  // Include vertical padding in the extent used by both lists and their scroll index.
  static double songExtent(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context);
    final extra = (scale.scale(16) + scale.scale(14) - 30).clamp(
      0.0,
      double.infinity,
    );
    return artwork + 22 + extra * 1.7;
  }
}
