import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

class PlayPauseShortcut extends SingleActivator {
  const PlayPauseShortcut()
    : super(LogicalKeyboardKey.space, includeRepeats: false);

  @override
  bool accepts(KeyEvent event, HardwareKeyboard state) {
    if (!super.accepts(event, state)) return false;
    return primaryFocus?.context
            ?.findAncestorStateOfType<EditableTextState>() ==
        null;
  }
}
