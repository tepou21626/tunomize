import 'dart:ui' as ui;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:provider/provider.dart';
import 'package:tunomize/ui/player/player_view_model.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tunomize/data/services/options.dart';
import 'package:tunomize/ui/core/brand_surface.dart';
import 'package:tunomize/ui/core/playback_motion.dart';

class _Player extends Fake with ChangeNotifier implements PlayerViewModel {
  @override
  final ValueNotifier<TrackStatus> selectedTrackStatus = ValueNotifier(
    TrackStatus.PAUSED,
  );
}

void main() {
  tearDown(options.values.clear);
  testWidgets(
    'header moves without moving controls and respects reduced motion',
    (tester) async {
      var taps = 0;
      final player = _Player();
      Widget app({bool reduce = false}) => MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
          child: ChangeNotifierProvider<PlayerViewModel>.value(
            value: player,
            child: child!,
          ),
        ),
        home: Scaffold(
          appBar: AppBar(
            flexibleSpace: const BrandSurface(),
            title: TextButton(
              onPressed: () => taps++,
              child: const Text('Home'),
            ),
          ),
          body: MediaQuery(
            data: MediaQueryData(disableAnimations: reduce),
            child: const Center(child: BrandSurface(child: Text('Drawer'))),
          ),
        ),
      );
      await tester.pumpWidget(app());
      final header = find.text('Home');
      final before = tester.getRect(header);
      Future<List<int>> pixels() async {
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find
              .descendant(
                of: find.byType(PlaybackCanvas).first,
                matching: find.byType(RepaintBoundary),
              )
              .first,
        );
        return (await tester.runAsync(() async {
          final image = await boundary.toImage();
          try {
            final data = await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            );
            return data!.buffer.asUint8List();
          } finally {
            image.dispose();
          }
        }))!;
      }

      expect(find.byType(PlaybackCanvas), findsNWidgets(2));
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
      player.selectedTrackStatus.value = TrackStatus.PLAYING;
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      expect(tester.binding.hasScheduledFrame, isTrue);
      final first = await pixels();
      await tester.pump(const Duration(seconds: 12));
      expect(await pixels(), isNot(orderedEquals(first)));
      expect(tester.getRect(header), before);
      await tester.tap(header);
      expect(taps, 1);

      player.selectedTrackStatus.value = TrackStatus.PAUSED;
      await tester.pumpAndSettle();
      final frozen = await pixels();
      await tester.pump(const Duration(seconds: 5));
      expect(await pixels(), orderedEquals(frozen));
      expect(tester.binding.hasScheduledFrame, isFalse);
      player.selectedTrackStatus.value = TrackStatus.PLAYING;
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isTrue);
      await tester.pumpWidget(app(reduce: true));
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
    },
  );
}
