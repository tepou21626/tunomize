import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tunomize/data/services/options.dart';
import 'package:tunomize/ui/core/overflow_label.dart';

void main() {
  tearDown(options.values.clear);
  testWidgets('text pauses at the end and snaps back before the next pass', (
    tester,
  ) async {
    options.values[Option.slideText] = 1;
    const title = 'An overflowing song title';
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(child: SizedBox(width: 96, child: OverflowLabel(title))),
      ),
    );
    final text = find.text(title);
    double x() => tester.getTopLeft(text).dx;
    final start = x();
    final distance = tester.getSize(text).width - 96;
    await tester.pump(Duration(milliseconds: 1100 + (distance * 32).round()));
    final end = x();
    expect((end - start).abs(), closeTo(distance, .01));
    await tester.pump(const Duration(milliseconds: 800));
    expect(x(), end);
    await tester.pump(const Duration(milliseconds: 200));
    expect(x(), start);
    await tester.pump(const Duration(milliseconds: 1500));
    expect((x() - start) / (end - start), inExclusiveRange(0, 1));
  });
  testWidgets(
    'switch sliding on and off over a hovered chip in an intrinsic layout',
    (tester) async {
      const title = 'A playlist with a very long name';
      var taps = 0;
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer();
      addTearDown(mouse.removePointer);
      Widget app() => MaterialApp(
        home: Scaffold(
          body: Center(
            child: IntrinsicWidth(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 160),
                child: ActionChip(
                  label: OverflowLabel(title),
                  onPressed: () => taps++,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpWidget(app());
      await mouse.moveTo(tester.getCenter(find.byType(ActionChip)));
      await tester.pumpAndSettle();
      final before = tester.getRect(find.byType(ActionChip));
      options.values[Option.slideText] = 1;
      await tester.pumpWidget(app());
      await tester.pump();
      expect(tester.takeException(), isNull);
      final start = tester.getTopLeft(find.text(title));
      await tester.pump(const Duration(seconds: 3));
      expect(tester.getTopLeft(find.text(title)).dx, lessThan(start.dx));
      expect(tester.getRect(find.byType(ActionChip)), before);
      await tester.tap(find.byType(ActionChip));
      expect(taps, 1);
      options.values[Option.slideText] = 0;
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('sliding stops when the title fits or motion is disabled', (
    tester,
  ) async {
    options.values[Option.slideText] = 1;
    const title = 'A long title';
    Widget app(double width, {bool reduced = false}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Center(
            child: SizedBox(width: width, child: const OverflowLabel(title)),
          ),
        ),
      ),
    );
    final text = find.text(title);
    await tester.pumpWidget(app(80));
    final start = tester.getTopLeft(text);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.getTopLeft(text).dx, greaterThan(start.dx));
    await tester.pumpWidget(app(700));
    await tester.pumpAndSettle();
    expect(tester.getSize(text).width, 700);
    await tester.pumpWidget(app(80, reduced: true));
    await tester.pumpAndSettle();
    expect(tester.getSize(text).width, 80);
    expect(tester.takeException(), isNull);
  });
  testWidgets('multi-line titles keep the same height while sliding', (
    tester,
  ) async {
    const title = 'Long album title with enough words to overflow two lines';
    Widget app() => MaterialApp(
      home: Center(
        child: SizedBox(width: 120, child: OverflowLabel(title, maxLines: 2)),
      ),
    );
    await tester.pumpWidget(app());
    final normal = tester.getSize(find.byType(OverflowLabel));
    options.values[Option.slideText] = 1;
    await tester.pumpWidget(app());
    await tester.pump(const Duration(seconds: 3));
    expect(tester.getSize(find.byType(OverflowLabel)), normal);
    expect(
      tester.getTopLeft(find.text(title)).dx,
      lessThan(tester.getTopLeft(find.byType(OverflowLabel)).dx),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });
}
