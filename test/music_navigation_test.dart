import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tunomize/ui/core/main_drawer.dart';

void main() {
  testWidgets('phone bar maps destinations to the existing screen IDs', (
    tester,
  ) async {
    final taps = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 320,
            child: MusicNavigation(selectedIndex: 2, onItemClicked: taps.add),
          ),
        ),
      ),
    );
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    for (final label in ['Home', 'Collection', 'Playlists', 'Queue']) {
      await tester.tap(find.text(label));
    }
    expect(taps, [0, 1, 3, 4]);
    expect(find.text('Settings'), findsNothing);
  });
  testWidgets('both sidebar sizes expose primary and secondary pages', (
    tester,
  ) async {
    final taps = <int>[];
    for (final extended in [true, false]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MusicNavigation(
              sidebar: true,
              extended: extended,
              selectedIndex: 6,
              onItemClicked: taps.add,
            ),
          ),
        ),
      );
      for (final label in [
        'Collection',
        'Studio',
        'Library tools',
        'Settings',
      ]) {
        await tester.tap(extended ? find.text(label) : find.byTooltip(label));
      }
    }
    expect(taps, [1, 5, 6, 2, 1, 5, 6, 2]);
  });
}
