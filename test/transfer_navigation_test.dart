import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/data/repositories/artists_repository.dart';
import 'package:tunomize/data/repositories/playlists_repository.dart';
import 'package:tunomize/data/repositories/tracks_repository.dart';
import 'package:tunomize/data/services/database_service.dart';
import 'package:tunomize/data/services/listening_log.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/library_tools/device_transfer_screen.dart';
import 'package:tunomize/ui/settings/settings_view_model.dart';

class _Tracks extends Fake implements TracksRepository {
  @override
  List<Track> get tracks => [];
}

class _Lists extends Fake with ChangeNotifier implements PlaylistsRepository {
  final pending = Completer<void>();
  @override
  Future<void> get initialized => pending.future;
}

class _Artists extends Fake with ChangeNotifier implements ArtistsRepository {}

class _Log extends Fake implements ListeningLog {}

class _Settings extends Fake with ChangeNotifier implements SettingsViewModel {}

void main() {
  testWidgets(
    'leaving and reopening the screen retains work until explicit cancellation',
    (tester) async {
      final lists = _Lists();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider(
              create: (_) => TransferSessions(),
              dispose: (_, s) => s.dispose(),
            ),
            Provider(create: (_) => DatabaseService()),
            Provider<TracksRepository>.value(value: _Tracks()),
            ChangeNotifierProvider<PlaylistsRepository>.value(value: lists),
            ChangeNotifierProvider<ArtistsRepository>.value(value: _Artists()),
            Provider<ListeningLog>.value(value: _Log()),
            ChangeNotifierProvider<SettingsViewModel>.value(value: _Settings()),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => const DeviceTransferScreen(),
                    ),
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      Future<void> tap(String text) async {
        await tester.tap(find.text(text));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump();
      }

      await tap('Open');
      await tap('Send music');
      await tap('Continue in background');
      await tap('Open');
      expect(find.text('Preparing transfer...'), findsOneWidget);
      await tap('Cancel');
      await tap('Open');
      expect(find.text('Send music'), findsOneWidget);
    },
  );
}
