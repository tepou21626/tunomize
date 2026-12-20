import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tunomize/ui/core/navigation_switcher.dart';

void main() {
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
