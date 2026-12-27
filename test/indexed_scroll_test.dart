import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunomize/ui/core/indexed_scroll.dart';

void main() {
  testWidgets('replacing a list keeps the index and marker usable', (
    tester,
  ) async {
    late ScrollController scroll;
    Widget screen(int key) => MaterialApp(
      home: IndexedScroll(
        alphabet: true,
        extent: 40,
        count: 100,
        label: (i) => i < 50 ? 'A' : 'B',
        builder: (controller) {
          scroll = controller;
          return ListView.builder(
            key: ValueKey(key),
            controller: controller,
            itemCount: 100,
            itemExtent: 40,
            itemBuilder: (_, _) => const SizedBox(),
          );
        },
      ),
    );

    await tester.pumpWidget(screen(1));
    await tester.pumpAndSettle();
    await tester.pumpWidget(screen(2));
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();
    expect(scroll.positions, hasLength(1));
    expect(find.byType(AnimatedOpacity), findsOneWidget);
    await tester.tap(find.text('B'));
    await tester.pump();
    expect(scroll.offset, 2000);
  });

  testWidgets('uneven sections align with the Songs thumb and connector', (
    tester,
  ) async {
    late ScrollController scroll;
    await tester.pumpWidget(
      MaterialApp(
        home: IndexedScroll(
          alphabet: true,
          count: 200,
          extent: 40,
          label: (i) => i < 140
              ? 'A'
              : i < 170
              ? 'I'
              : 'T',
          builder: (controller) {
            scroll = controller;
            return ListView.builder(
              controller: controller,
              itemCount: 200,
              itemExtent: 40,
              itemBuilder: (_, _) => const SizedBox(),
            );
          },
        ),
      ),
    );
    await tester.pump();
    final track = tester.getRect(find.byType(RawScrollbar));
    final initial = tester.getCenter(find.text('I'));
    final expected =
        track.top + track.height * (140 * 40 + track.height / 2) / 8000;
    expect(initial.dy, closeTo(expected, 0.01));
    await tester.tapAt(initial);
    await tester.pump();
    expect(scroll.offset, 5600);
    final line = tester.getRect(
      find.byWidgetPredicate(
        (w) => w is Container && w.constraints?.maxHeight == 4,
      ),
    );
    expect(line.center.dy, closeTo(expected, 0.01));
    expect(line.right, inInclusiveRange(track.right - 9, track.right));
  });

  testWidgets('compact index keeps hidden initials reachable', (tester) async {
    late ScrollController scroll;
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            height: 264,
            child: IndexedScroll(
              alphabet: true,
              extent: 40,
              count: 260,
              label: (i) => String.fromCharCode(65 + i ~/ 10),
              builder: (controller) {
                scroll = controller;
                return ListView.builder(
                  controller: controller,
                  itemExtent: 40,
                  itemCount: 260,
                  itemBuilder: (_, _) => const SizedBox(),
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Z'), findsOneWidget);
    expect(find.text('B'), findsNothing);
    expect(tester.widget<Text>(find.text('D')).style?.fontSize, 14);
    final center = tester.getCenter(find.text('D'));
    await tester.tapAt(center);
    await tester.pump();
    expect(scroll.offset, 1200);
    await tester.tapAt(center - const Offset(0, 14));
    await tester.pump();
    expect(scroll.offset, 400);
  });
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
