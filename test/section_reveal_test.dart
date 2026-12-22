import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tunomize/ui/core/section_reveal.dart';
import 'package:tunomize/ui/library_tools/library_tools.dart';

void main() {
  testWidgets('tools stack on phones and pair on wide screens', (tester) async {
    for (final width in [360.0, 800.0]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(width: width, child: const LibraryTools()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final first = tester.getTopLeft(find.text('Device transfer'));
      final second = tester.getTopLeft(find.text('Duplicate finder'));
      final cards = find.byType(Card);
      expect(cards, findsNWidgets(4));
      expect({
        for (int i = 0; i < 4; i++) tester.getSize(cards.at(i)),
      }, hasLength(1));
      expect(
        tester
            .widget<InkWell>(
              find.descendant(of: cards.first, matching: find.byType(InkWell)),
            )
            .mouseCursor,
        SystemMouseCursors.click,
      );
      expect(first.dy == second.dy, width == 800);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('reduced motion skips staggered entrances', (tester) async {
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: SectionReveal(builder: (reveal) => reveal(5, const SizedBox())),
      ),
    );
    expect(
      tester.widget<FadeTransition>(find.byType(FadeTransition)).opacity.value,
      1,
    );
    expect(tester.hasRunningAnimations, isFalse);
  });
}
