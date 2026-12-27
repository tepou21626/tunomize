import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tunomize/ui/core/section_reveal.dart';

void main() {
  Widget page({bool reduced = false}) => MediaQuery(
    data: MediaQueryData(disableAnimations: reduced),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: SectionReveal.list(
        padding: EdgeInsets.zero,
        children: [
          for (var i = 0; i < 20; i++) ...[
            const SizedBox(height: 2),
            Text('Row $i'),
          ],
        ],
      ),
    ),
  );

  testWidgets('stagger is bounded and does not restart on rebuild', (
    tester,
  ) async {
    await tester.pumpWidget(page());
    final fades = find.byType(FadeTransition);
    expect(fades, findsNWidgets(12));
    double opacity(int i) =>
        tester.widget<FadeTransition>(fades.at(i)).opacity.value;
    await tester.pump(const Duration(milliseconds: 80));
    expect(opacity(0), greaterThan(opacity(4)));
    await tester.pumpAndSettle();
    await tester.pumpWidget(page());
    expect(opacity(11), 1);
  });

  testWidgets('reduced motion shows all sections immediately', (tester) async {
    await tester.pumpWidget(page(reduced: true));
    for (final fade in tester.widgetList<FadeTransition>(
      find.byType(FadeTransition),
    )) {
      expect(fade.opacity.value, 1);
    }
  });
}
