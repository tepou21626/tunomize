import 'dart:typed_data';
import 'package:flutter/gestures.dart';
import 'cover_fixture.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tunomize/ui/player/widgets/player_background.dart';
import 'package:tunomize/ui/home/widgets/home_screen.dart'
    show ArtworkThemeBuilder;
import 'package:tunomize/ui/core/album_accent.dart';

void main() {
  testWidgets('cover changes only rebuild the app for a new theme color', (
    tester,
  ) async {
    final source = ValueNotifier<Uint8List?>(null);
    final colors = <Color?>[];
    Future<void> show(bool enabled) => tester.pumpWidget(
      ArtworkThemeBuilder(
        cover: enabled ? source : null,
        builder: (_, color) {
          colors.add(color);
          return const SizedBox();
        },
      ),
    );
    final bytes = (await tester.runAsync(() => cover(Colors.blue)))!;
    final accent = await tester.runAsync(() => coverColor(bytes));
    expect(accent, isNotNull);
    await show(false);
    source.value = bytes;
    await tester.pump();
    expect(colors, [null]);
    await show(true);
    await tester.runAsync(() => coverColor(bytes));
    await tester.pump();
    expect(colors.last, accent);
    colors.clear();
    source.value = null;
    await tester.pump(const Duration(milliseconds: 50));
    source.value = bytes;
    await tester.runAsync(() => coverColor(bytes));
    await tester.pumpAndSettle();
    expect(colors, isEmpty);
    source.value = null;
    await tester.pump(const Duration(milliseconds: 300));
    expect(colors, [null]);
    await show(false);
    source.dispose();
  });

  testWidgets('hover expands the collapsed panel upward from the bottom', (
    tester,
  ) async {
    const controls = SizedBox(height: 76);
    Future<void> show(bool collapsed) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: PlayerBackground(
              collapsed: collapsed,
              cover: null,
              child: controls,
            ),
          ),
        ),
      ),
    );
    await show(true);
    final panel = find
        .descendant(
          of: find.byType(PlayerBackground),
          matching: find.byType(DecoratedBox),
        )
        .first;
    final content = find.byWidget(controls);
    final origin = tester.getTopLeft(panel);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(panel));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(panel), origin + const Offset(0, -8));
    expect(tester.getBottomLeft(panel), origin + const Offset(0, 76));
    expect(tester.getTopLeft(content), origin + const Offset(0, -4));
    await show(false);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(panel), origin + const Offset(-10, 8));
  });

  testWidgets(
    'cover tint fades between tracks and tolerates a temporary missing cover',
    (tester) async {
      final red = await tester.runAsync(() => cover(const Color(0xffff0000)));
      final blue = await tester.runAsync(() => cover(const Color(0xff0000ff)));
      Future<void> show(Uint8List? bytes) => tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PlayerBackground(
              cover: bytes,
              child: const SizedBox(height: 80),
            ),
          ),
        ),
      );
      final box = find
          .descendant(
            of: find.byType(PlayerBackground),
            matching: find.byType(DecoratedBox),
          )
          .first;
      Color tint(BoxDecoration decoration) =>
          (decoration.gradient! as LinearGradient).colors.first;
      Color visible() =>
          tint(tester.widget<DecoratedBox>(box).decoration as BoxDecoration);
      Future<void> waitForTint() async {
        for (var i = 0; i < 100; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump();
          final target =
              tester
                      .widget<AnimatedContainer>(
                        find.byType(AnimatedContainer).first,
                      )
                      .decoration
                  as BoxDecoration;
          if (tint(target) != visible()) return;
        }
        fail('No tint animation');
      }

      await show(red);
      await waitForTint();
      await tester.pumpAndSettle();
      final first = visible();
      expect(first.a, inExclusiveRange(0, 1));
      expect(first.r, greaterThan(first.b));
      await show(null);
      await tester.pump(const Duration(milliseconds: 100));
      expect(visible(), first);
      await show(blue);
      await waitForTint();
      await tester.pump(const Duration(milliseconds: 325));
      final halfway = visible();
      await tester.pumpAndSettle();
      final last = visible();
      expect(last.b, greaterThan(last.r));
      expect(halfway.r, inExclusiveRange(last.r, first.r));
      await show(null);
      await tester.pump(const Duration(milliseconds: 260));
      await tester.pumpAndSettle();
      expect(
        visible(),
        Theme.of(
          tester.element(box),
        ).colorScheme.primaryContainer.withValues(alpha: .76),
      );
    },
  );
}
