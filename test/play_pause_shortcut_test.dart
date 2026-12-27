import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunomize/ui/home/widgets/play_pause_shortcut.dart';

void main() {
  testWidgets('Space toggles once per press and leaves text input alone', (
    tester,
  ) async {
    var toggles = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: CallbackShortcuts(
          bindings: {const PlayPauseShortcut(): () => toggles++},
          child: const Focus(
            autofocus: true,
            child: Material(child: TextField()),
          ),
        ),
      ),
    );
    await tester.pump();
    const space = LogicalKeyboardKey.space;
    await tester.sendKeyDownEvent(space);
    await tester.sendKeyRepeatEvent(space);
    await tester.sendKeyUpEvent(space);
    expect(toggles, 1);
    await tester.showKeyboard(find.byType(TextField));
    await tester.sendKeyEvent(space);
    expect(toggles, 1);
  });
}
