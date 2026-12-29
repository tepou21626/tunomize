import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tunomize/ui/core/main_drawer.dart';

import 'package:tunomize/data/services/options.dart';

import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/player/player_view_model.dart';

class _Player extends Fake with ChangeNotifier implements PlayerViewModel {
  @override
  final selectedTrackStatus = ValueNotifier(TrackStatus.PAUSED);
}

void main() {
  testWidgets('pinning Studio keeps Queue available in the drawer', (
    tester,
  ) async {
    options.values[Option.shortcut] = 2;
    addTearDown(() => options.values.remove(Option.shortcut));
    final taps = <int>[];
    await tester.pumpWidget(
      ChangeNotifierProvider<PlayerViewModel>(
        create: (_) => _Player(),
        child: MaterialApp(
          home: Scaffold(
            drawer: MainDrawer(selectedIndex: 0, onItemClicked: taps.add),
            bottomNavigationBar: MusicNavigation(
              selectedIndex: 0,
              onItemClicked: taps.add,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Studio'));
    tester.state<ScaffoldState>(find.byType(Scaffold)).openDrawer();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Queue'));
    expect(taps, [5, 4]);
  });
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
