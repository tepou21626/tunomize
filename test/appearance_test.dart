import 'dart:convert';
import 'dart:typed_data';
import 'package:tunomize/domain/models/track.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/ui/player/player_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunomize/ui/studio/appearance.dart';
import 'package:tunomize/ui/settings/settings_view_model.dart';

class _Player extends Fake with ChangeNotifier implements PlayerViewModel {
  @override
  final selectedTrack = ValueNotifier<Track?>(null);
  @override
  final selectedAlbumCover = ValueNotifier<Uint8List?>(null);
}

class _Settings extends Fake with ChangeNotifier implements SettingsViewModel {
  @override
  int palette = 0;
  @override
  Color get seed => SettingsViewModel.palettes.values.elementAt(palette);
  @override
  bool artworkTheme = false;
  @override
  bool isDarkTheme = false;
  @override
  void setPalette(int i) {
    palette = i;
    notifyListeners();
  }

  @override
  void setArtworkTheme(bool value) {
    artworkTheme = value;
    notifyListeners();
  }

  @override
  Future<void> setDarkTheme(bool value) async {
    isDarkTheme = value;
    notifyListeners();
  }
}

void main() {
  testWidgets('Studio previews and selects a palette at phone width', (
    tester,
  ) async {
    final settings = _Settings();
    await tester.binding.setSurfaceSize(const Size(320, 680));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SettingsViewModel>.value(value: settings),
          ChangeNotifierProvider<PlayerViewModel>.value(value: _Player()),
        ],
        child: const MaterialApp(home: Scaffold(body: StudioTabs())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Player preview'), findsOneWidget);
    await tester.tap(find.text('Lagoon'));
    await tester.pumpAndSettle();
    expect(settings.palette, 1);
  });
  test('theme transfer validates the full file before applying settings', () {
    final theme = {
      'tunomizeTheme': 1,
      'palette': 2,
      'artwork': false,
      'dark': true,
      for (final option in themeOptions) option.name: option.initial,
    };
    expect(decodeTheme(jsonEncode(theme)), theme);
    expect(decodeTheme(jsonEncode({...theme, 'palette': 8}))['palette'], 2);
    final legacy = Map.of(theme);
    for (final option in extraThemeOptions) {
      legacy.remove(option.name);
    }
    expect(decodeTheme(jsonEncode(legacy)), theme);
    for (final invalid in [
      {'indicator': 3},
      {'customAccent': 0x1000001},
      {'palette': -1},
      {'corners': 49},
      {'density': '1'},
      {'artwork': null},
      {'tunomizeTheme': 2},
    ]) {
      expect(
        () => decodeTheme(jsonEncode({...theme, ...invalid})),
        throwsFormatException,
      );
    }
  });
  test(
    'six-section backups stay valid while malformed orders are rejected',
    () {
      final prefs = <String, dynamic>{
        'palette': 0,
        'artwork': false,
        'dark': true,
        'order': SettingsViewModel.sections.take(6).toList(),
        'hidden': 1,
        'fade': 5,
        'recentLimit': 50,
        'recentDays': 7,
        'mostPlayed': 50,
      };
      SettingsViewModel.validatePreferences(prefs);
      prefs['order'] = List.filled(6, 'Spotlight');
      expect(
        () => SettingsViewModel.validatePreferences(prefs),
        throwsFormatException,
      );
    },
  );
}
