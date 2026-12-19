import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tunomize/ui/player/widgets/player_background.dart';

Future<Uint8List> cover(Color color) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawColor(color, ui.BlendMode.src);
  final picture = recorder.endRecording();
  final image = await picture.toImage(8, 8);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List();
}

void main() {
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
        Theme.of(tester.element(box)).colorScheme.primaryContainer,
      );
    },
  );
}
