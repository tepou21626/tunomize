import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tunomize/ui/core/desktop_hover.dart';
import 'package:tunomize/ui/home/widgets/home_screen.dart';

void main() {
  testWidgets(
    'Windows interactive controls show a hand without shifting layout',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(Colors.indigo, Brightness.light),
          home: Scaffold(
            body: Column(
              children: [
                IconButton(
                  onPressed: () {},
                  icon: const Icon(Icons.play_arrow),
                ),
                const IconButton(onPressed: null, icon: Icon(Icons.pause)),
                FilledButton(onPressed: () {}, child: const Text('Save')),
                TextButton(onPressed: () {}, child: const Text('Cancel')),
                OutlinedButton(onPressed: () {}, child: const Text('Browse')),
                FilterChip(
                  mouseCursor: windowsClickCursor,
                  label: const Text('Rock'),
                  onSelected: (_) {},
                ),
                ListTile(title: const Text('Song'), onTap: () {}),
                Switch(value: true, onChanged: (_) {}),
                Slider(value: .5, onChanged: (_) {}),
                const DesktopHover(child: Icon(Icons.drag_handle)),
                const TextField(),
              ],
            ),
          ),
        ),
      );
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      Future<void> check(Finder target, MouseCursor cursor) async {
        final rect = tester.getRect(target);
        await mouse.moveTo(rect.center);
        await tester.pumpAndSettle();
        expect(
          tester.binding.mouseTracker.debugDeviceActiveCursor(1),
          cursor,
          reason: target.toString(),
        );
        expect(tester.getRect(target), rect);
      }

      await check(find.byType(IconButton).first, SystemMouseCursors.click);
      expect(
        tester
            .widget<AnimatedScale>(
              find.descendant(
                of: find.byType(IconButton).first,
                matching: find.byType(AnimatedScale),
              ),
            )
            .scale,
        greaterThan(1),
      );
      await check(find.byIcon(Icons.pause), SystemMouseCursors.basic);
      for (final type in [
        FilledButton,
        TextButton,
        OutlinedButton,
        FilterChip,
        ListTile,
        Switch,
        Slider,
        DesktopHover,
      ]) {
        await check(find.byType(type), SystemMouseCursors.click);
      }
      await check(find.byType(TextField), SystemMouseCursors.text);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}
