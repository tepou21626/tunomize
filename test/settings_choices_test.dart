import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tunomize/data/services/options.dart';
import 'package:tunomize/ui/settings/widgets/extra_settings.dart';

void main() {
  for (final dark in [false, true]) {
    testWidgets(
      'Settings selectors show padded choices and selected checks (dark: $dark)',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? ThemeData.dark() : ThemeData.light(),
            home: Scaffold(
              body: MediaQuery(
                data: MediaQueryData(
                  textScaler: TextScaler.linear(dark ? 1.5 : 1),
                ),
                child: SizedBox(
                  width: 280,
                  child: Column(
                    children: [
                      choice(Option.motion, 'Animation speed', [
                        'Off',
                        'Reduced',
                        'Normal',
                        'Fast',
                      ]),
                      choice(Option.backups, 'Automatic backups', [
                        'Off',
                        'Daily',
                        'Weekly',
                      ]),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        for (final label in ['Normal', 'Off']) {
          final trigger = find.text(label);
          expect(
            tester
                .getSize(
                  find.ancestor(
                    of: trigger,
                    matching: find.byType(FilledButton),
                  ),
                )
                .width,
            greaterThan(tester.getSize(trigger).width + 24),
          );
          await tester.tap(trigger);
          await tester.pumpAndSettle();
          expect(find.byIcon(Icons.check_rounded), findsOneWidget);
          expect(find.text(label), findsNWidgets(2));
          await tester.tap(find.byIcon(Icons.check_rounded));
          await tester.pumpAndSettle();
          expect(find.byIcon(Icons.check_rounded), findsNothing);
          expect(tester.takeException(), isNull);
        }
      },
    );
  }
}
