import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tunomize/ui/core/navigation_switcher.dart';

void main() {
  testWidgets('primary pages build once and switch in a single frame', (
    tester,
  ) async {
    final builds = <int>[];
    final pages = {
      for (final id in [0, 1, 3])
        id: Builder(
          builder: (_) {
            builds.add(id);
            return Text('page $id');
          },
        ),
    };
    final visited = <int>{};
    for (final id in [0, 1, 3, 0, 3, 1]) {
      await tester.pumpWidget(
        MaterialApp(
          home: LazyNavigationStack(index: id, pages: pages),
        ),
      );
      expect(find.text('page $id'), findsOneWidget);
      expect(find.byType(Text), findsOneWidget);
      visited.add(id);
      expect(builds, visited.toList());
    }
  });

  testWidgets('instant navigation replaces the page in one frame', (
    tester,
  ) async {
    Widget page(String label) => MaterialApp(
      home: NavigationSwitcher(
        animate: false,
        child: Text(label, key: ValueKey(label)),
      ),
    );
    await tester.pumpWidget(page('Home'));
    await tester.pumpWidget(page('Songs'));
    expect(find.text('Home', skipOffstage: false), findsNothing);
    expect(find.text('Songs'), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  for (final reduced in [false, true]) {
    testWidgets('navigation respects reduced motion ($reduced)', (
      tester,
    ) async {
      var taps = 0;
      Widget page(String label) => MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduced),
          child: NavigationSwitcher(
            child: GestureDetector(
              key: ValueKey(label),
              behavior: HitTestBehavior.opaque,
              onTap: () => taps++,
              child: Center(child: Text(label)),
            ),
          ),
        ),
      );
      await tester.pumpWidget(page('Home'));
      await tester.pumpWidget(page('Genres'));
      await tester.pump(const Duration(milliseconds: 80));
      expect(find.text('Home'), reduced ? findsNothing : findsOneWidget);
      final slide = tester.widget<SlideTransition>(
        find
            .ancestor(
              of: find.text('Genres'),
              matching: find.byType(SlideTransition),
            )
            .first,
      );
      expect(slide.position.value.dy, reduced ? isZero : greaterThan(0));
      await tester.tap(find.text('Genres'));
      expect(taps, 1);
      await tester.pumpAndSettle();
      expect(find.text('Home'), findsNothing);
      expect(slide.position.value, Offset.zero);
    });
  }
}
