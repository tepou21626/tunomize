import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunomize/ui/core/indexed_scroll.dart';

void main() {
  testWidgets('connector meets the thumb throughout an inset track', (
    tester,
  ) async {
    late ScrollController scroll;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            padding: EdgeInsets.fromLTRB(0, 48, 20, 12),
          ),
          child: IndexedScroll(
            extent: 60,
            count: 1000,
            label: (_) => 'A',
            builder: (controller) {
              scroll = controller;
              return ListView.builder(
                controller: controller,
                padding: EdgeInsets.zero,
                itemExtent: 60,
                itemCount: 1000,
                itemBuilder: (_, _) => const SizedBox(),
              );
            },
          ),
        ),
      ),
    );
    final track = tester.getRect(find.byType(RawScrollbar));
    for (final fraction in [0.5, 1.0, 0.0]) {
      scroll.jumpTo(scroll.position.maxScrollExtent * fraction);
      await tester.pump();
      final line = tester.getRect(
        find.descendant(
          of: find.byType(IndexedScroll),
          matching: find.byWidgetPredicate(
            (w) => w is Container && w.constraints?.maxHeight == 4,
          ),
        ),
      );
      expect(
        line.center.dy,
        closeTo(48 + 18 + fraction * (track.height - 60 - 36), 0.01),
      );
      expect(line.right, inInclusiveRange(track.right - 29, track.right - 20));
      expect(
        line.left,
        lessThan(tester.getRect(find.byType(Material).last).right),
      );
    }
  });
}
