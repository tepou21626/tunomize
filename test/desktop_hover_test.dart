import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tunomize/ui/core/desktop_hover.dart';
import 'package:tunomize/ui/core/main_drawer.dart';
import 'package:tunomize/ui/home/widgets/home_screen.dart';

void main() {
  testWidgets('Windows navigation, tabs and selection controls use a hand', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(Colors.indigo, Brightness.dark),
        home: DefaultTabController(
          length: 2,
          child: Scaffold(
            bottomNavigationBar: MusicNavigation(
              selectedIndex: 0,
              onItemClicked: (_) {},
            ),
            body: Column(
              children: [
                const TabBar(
                  tabs: [
                    Tab(text: 'Songs'),
                    Tab(text: 'Albums'),
                  ],
                ),
                Checkbox(value: false, onChanged: (_) {}),
                const Checkbox(value: false, onChanged: null),
                FloatingActionButton(
                  onPressed: () {},
                  child: const Icon(Icons.shuffle),
                ),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('OR')),
                    ButtonSegment(value: true, label: Text('AND')),
                  ],
                  selected: const {false},
                  onSelectionChanged: (_) {},
                ),
                MenuItemButton(onPressed: () {}, child: const Text('Sort')),
              ],
            ),
          ),
        ),
      ),
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    for (final target in [
      find.text('Collection'),
      find.text('Albums'),
      find.byType(Checkbox).first,
      find.byIcon(Icons.shuffle),
      find.text('AND'),
      find.text('Sort'),
    ]) {
      await mouse.moveTo(tester.getCenter(target));
      await tester.pumpAndSettle();
      expect(
        tester.binding.mouseTracker.debugDeviceActiveCursor(1),
        SystemMouseCursors.click,
        reason: target.toString(),
      );
    }
    await mouse.moveTo(tester.getCenter(find.byType(Checkbox).last));
    await tester.pumpAndSettle();
    expect(
      tester.binding.mouseTracker.debugDeviceActiveCursor(1),
      SystemMouseCursors.basic,
    );
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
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
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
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
