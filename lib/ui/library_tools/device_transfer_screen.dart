import 'dart:async';
import 'package:tunomize/data/services/library_sync.dart';
import 'package:tunomize/data/services/library_backup.dart';
import 'package:tunomize/data/services/database_service.dart';
import 'package:tunomize/data/services/listening_log.dart';
import 'package:tunomize/data/repositories/artists_repository.dart';
import 'dart:io';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:tunomize/data/repositories/tracks_repository.dart';
import 'package:tunomize/data/repositories/playlists_repository.dart';
import 'package:tunomize/data/services/device_transfer.dart';
import 'package:tunomize/domain/models/track.dart';
import '../settings/settings_view_model.dart';

class DeviceTransferScreen extends StatefulWidget {
  const DeviceTransferScreen({super.key});
  @override
  State<DeviceTransferScreen> createState() => _DeviceTransferState();
}

enum _Step { start, select, host, join, review, working, finished }

class TransferSessions {
  _TransferSession? _current;
  _TransferSession _open(BuildContext context) =>
      _current ??= _TransferSession(context);

  void _leave(_TransferSession session) {
    if (session.active || !identical(session, _current)) return;
    _current = null;
    session.dispose();
  }

  void dispose() => _current?.dispose();
}

class _TransferSession extends ChangeNotifier {
  _TransferSession(BuildContext context)
    : db = context.read<DatabaseService>(),
      lists = context.read<PlaylistsRepository>(),
      log = context.read<ListeningLog>(),
      repo = context.read<TracksRepository>(),
      artists = context.read<ArtistsRepository>(),
      settings = context.read<SettingsViewModel>();
  final DatabaseService db;
  final PlaylistsRepository lists;
  final ListeningLog log;
  final TracksRepository repo;
  final ArtistsRepository artists;
  final SettingsViewModel settings;
  static const channel = MethodChannel('tunomize/transfer');
  bool background = false;
  bool disposed = false;
  bool get active =>
      !cancelled &&
      (step == _Step.working || step == _Step.host || step == _Step.review);
  Completer<bool>? approval;
  String? code;
  Future<void> begin() async {
    if (!Platform.isAndroid) return;
    if (await Permission.notification.status.isDenied) {
      await Permission.notification.request();
    }
    check();
    channel.setMethodCallHandler((call) async {
      if (call.method == 'timeout') {
        stop();
        step = _Step.finished;
        report(
          'Android ended this background transfer. Reconnect to continue.',
        );
      }
    });
    background = true;
    await channel.invokeMethod<void>('start');
  }

  void end() {
    if (!background) return;
    background = false;
    channel.setMethodCallHandler(null);
    unawaited(
      channel.invokeMethod<void>('stop').catchError((Object e) {
        debugPrint('Could not stop transfer service: $e');
      }),
    );
  }

  _Step step = _Step.start;
  final address = TextEditingController(), pin = TextEditingController();
  TransferHost? host;
  TransferClient? client;
  Timer? expiry;
  Completer<void>? pause;
  bool downloading = false;
  bool includeData = false;
  final matches = <String, Track>{};
  String status = '', query = '', ip = '';
  List<String> addresses = [];
  List<Track> tracks = [];
  List<SharedSong> missing = [];
  final selected = <String>{};
  double? progress;
  bool cancelled = false;
  void update() {
    if (!disposed) notifyListeners();
  }

  void report(String message) {
    status = message;
    update();
  }

  void stop() {
    if (cancelled) return;
    cancelled = true;
    end();
    answer(false);
    pause?.complete();
    pause = null;
    expiry?.cancel();
    host?.close();
    client?.close();
  }

  @override
  void dispose() {
    disposed = true;
    stop();
    address.dispose();
    pin.dispose();
    super.dispose();
  }

  void check() {
    if (cancelled) throw const HttpException('Transfer cancelled.');
  }

  Future<void> run(
    Future<void> Function() action, {
    bool protect = false,
  }) async {
    step = _Step.working;
    report('Preparing transfer...');
    try {
      if (protect) await begin();
      check();
      await action();
    } catch (e) {
      if (cancelled) return;
      stop();
      step = _Step.finished;
      report('Transfer stopped. $e');
    } finally {
      if (step != _Step.host) end();
    }
  }

  Future<SongIndex> index(List<Track> values) => SongIndex.build(values, (i) {
    check();
    progress = i / values.length;
    report('Checking song ${i + 1} of ${values.length}');
  });
  Future<bool> approve(String value) async {
    if (cancelled) return false;
    code = value;
    approval = Completer<bool>();
    update();
    return approval!.future;
  }

  void answer(bool allowed) {
    approval?.complete(allowed);
    approval = null;
    code = null;
    if (!cancelled) update();
  }

  Future<void> share() async {
    final songs = await index(
      tracks.where((t) => selected.contains(t.path)).toList(),
    );
    check();
    if (songs.files.isEmpty) {
      throw const FileSystemException('No readable songs');
    }
    if (includeData) {
      report('Preparing library data...');
      final full = songs.files.length == tracks.length;
      await shareLibraryData(
        songs,
        tracks,
        lists.playlists,
        db,
        full ? await log.days() : [],
        full: full,
      );
      check();
    }
    progress = null;
    report('Creating HTTPS session...');
    final server = await TransferHost.open(
      InternetAddress(ip),
      songs,
      approve,
      (message) {
        if (cancelled || step == _Step.finished) return;
        expiry?.cancel();
        if (message == 'Transfer complete.') {
          step = _Step.finished;
          end();
        } else {
          expiry = Timer(const Duration(minutes: 30), () {
            stop();
            step = _Step.finished;
            report('Session expired. Reconnect to continue.');
          });
        }
        report(message);
      },
    );
    if (cancelled) {
      await server.close();
      return;
    }
    host = server;
    step = _Step.host;
    expiry = Timer(const Duration(minutes: 5), () {
      stop();
      step = _Step.finished;
      report('Pairing expired. Start a new transfer.');
    });
    report('Sharing ${songs.files.length} songs. Pair within 5 minutes.');
  }

  Future<void> connect() async {
    final peer = TransferClient(
      address.text.trim(),
      pin.text.trim().toLowerCase(),
    );
    client = peer;
    report('Confirm ${peer.code} on the sending device.');
    final remote = await peer.library();
    check();
    final sizes = remote.map((s) => s.size).toSet();
    final candidates = <Track>[];
    for (final t in tracks) {
      check();
      if (sizes.contains((await File(t.path).stat()).size)) candidates.add(t);
    }
    final local = await index(candidates);
    check();
    final byPath = {for (final t in tracks) t.path: t};
    final ids = remote.map((s) => s.hash).toSet();
    for (final e in local.files.entries) {
      if (ids.contains(e.key)) matches[e.key] = byPath[e.value.path]!;
    }
    missing = remote.where((s) => !local.files.containsKey(s.hash)).toList();
    selected.addAll(missing.map((s) => s.hash));
    step = _Step.review;
    report(
      '${remote.length - missing.length} already in your library. ${missing.length} new songs.',
    );
    if (missing.isEmpty && !peer.hasData) {
      await peer.done();
      step = _Step.finished;
      client?.close();
      update();
    }
  }

  Future<void> download() async {
    final saved = selected.isEmpty ? 0 : await downloadSongs();
    check();
    var message = 'Saved $saved songs.';
    if (includeData) {
      if (saved > 0) {
        final sizes = missing
            .where((s) => selected.contains(s.hash))
            .map((s) => s.size)
            .toSet();
        final candidates = <Track>[];
        for (final t in repo.tracks) {
          if (sizes.contains((await File(t.path).stat()).size)) {
            candidates.add(t);
          }
        }
        final received = await index(candidates);
        final byPath = {for (final t in candidates) t.path: t};
        for (final e in received.files.entries) {
          if (selected.contains(e.key)) matches[e.key] = byPath[e.value.path]!;
        }
      }
      check();
      progress = null;
      report('Merging library data...');
      await lists.initialized;
      final sync = LibrarySync.read(
        await client!.data('manifest', backupLimit),
        matches,
        lists.playlists,
      );
      await log.flush();
      check();
      await sync.plan.merge(db);
      repo.mergePlayCounts(sync.plan.counts);
      await lists.initialize();
      await lists.refreshMostPlayed();
      await sync.copyAssets(db, client!.data, check);
      if (sync.images > 0) await artists.reloadImages();
      message +=
          ' Merged library data for ${sync.plan.counts.length} songs. Added ${sync.images} artist images and ${sync.lyrics} lyrics files.';
      if (sync.skipped > 0) {
        message +=
            ' Skipped ${sync.skipped} unreadable images or lyrics files.';
      }
      if (sync.plan.missing.isNotEmpty) {
        message += ' ${sync.plan.missing.length} songs unmatched.';
      }
    }
    await client!.done();
    client?.close();
    step = _Step.finished;
    report(message);
  }

  Future<int> downloadSongs() async {
    await settings.ready;
    final android = Platform.isAndroid;
    final scoped =
        android && (await DeviceInfoPlugin().androidInfo).version.sdkInt >= 29;
    if (android && !scoped && !(await Permission.storage.request()).isGranted) {
      throw const FileSystemException('Storage permission required');
    }
    final folder = Directory(
      android
          ? '/storage/emulated/0/Music/Tunomize'
          : '${Platform.environment['USERPROFILE']}\\Music\\Tunomize',
    );
    final temp = scoped
        ? await getTemporaryDirectory()
        : await folder.create(recursive: true);
    final batch = missing.where((s) => selected.contains(s.hash)).toList();
    var saved = 0;
    downloading = true;
    try {
      for (final song in batch) {
        check();
        await client!.receive(
          song,
          temp,
          (n) async {
            if (pause != null) await pause!.future;
            check();
            progress = n / song.size;
            report('${saved + 1} of ${batch.length} - ${song.name}');
          },
          (source) async {
            check();
            if (scoped) {
              await const MethodChannel('tunomize/media').invokeMethod<void>(
                'publishSong',
                {'path': source.path, 'name': song.filename},
              );
            } else {
              await saveSong(source, folder, song);
            }
            saved++;
          },
        );
      }
    } finally {
      downloading = false;
      if (saved > 0) {
        progress = null;
        report('Updating music library...');
        final dirs = settings.musicDirectories;
        if (dirs.any(
          (d) =>
              folder.path == d ||
              folder.path.startsWith('$d${Platform.pathSeparator}'),
        )) {
          await settings.rescan();
        } else {
          await settings.setMusicDirectories([...dirs, folder.path]);
        }
      }
    }
    return saved;
  }
}

class _DeviceTransferState extends State<DeviceTransferScreen> {
  late final TransferSessions owner;
  late final _TransferSession session;
  @override
  void initState() {
    super.initState();
    owner = context.read<TransferSessions>();
    session = owner._open(context)..addListener(_refresh);
  }

  void _refresh() => setState(() {});
  @override
  void dispose() {
    session.removeListener(_refresh);
    owner._leave(session);
    super.dispose();
  }

  Future<void> scan() async {
    var found = false;
    final value = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (c) => Scaffold(
          appBar: AppBar(title: const Text('Scan Tunomize code')),
          body: MobileScanner(
            onDetect: (event) {
              for (final barcode in event.barcodes) {
                final data = barcode.rawValue;
                if (!found &&
                    data != null &&
                    RegExp(
                      r'^tunomize:([0-9.]+:[0-9]+):[a-f0-9]{64}$',
                    ).hasMatch(data)) {
                  found = true;
                  Navigator.pop(c, data);
                }
              }
            },
          ),
        ),
      ),
    );
    if (value == null || !mounted) return;
    final fields = value.split(':');
    session.address.text = '${fields[1]}:${fields[2]}';
    session.pin.text = fields.last;
    await session.run(session.connect, protect: true);
  }

  Widget selection(bool sending) {
    final search = session.query.toLowerCase();
    final rows = sending
        ? [
            for (final t in session.tracks)
              (t.path, '${t.artist} - ${t.title}', t.album ?? ''),
          ]
        : [
            for (final s in session.missing)
              (s.hash, s.name, '${(s.size / 1048576).toStringAsFixed(1)} MB'),
          ];
    final visible = rows
        .where((r) => '${r.$2} ${r.$3}'.toLowerCase().contains(search))
        .toList();
    final bytes = session.missing
        .where((s) => session.selected.contains(s.hash))
        .fold<int>(0, (n, s) => n + s.size);
    final lists = context.read<PlaylistsRepository>().playlists;
    return Column(
      children: [
        Expanded(
          child: CustomScrollView(
            slivers: [
              SliverList.list(
                children: [
                  if (sending)
                    DropdownButton<String>(
                      mouseCursor: WidgetStateMouseCursor.clickable,
                      dropdownMenuItemMouseCursor:
                          WidgetStateMouseCursor.clickable,
                      value: session.ip,
                      isExpanded: true,
                      items: [
                        for (final a in session.addresses)
                          DropdownMenuItem(
                            value: a,
                            child: Text('Share on $a'),
                          ),
                      ],
                      onChanged: (a) => setState(() => session.ip = a!),
                    )
                  else
                    Text(
                      '${session.status} Save to Music/Tunomize and add it to the library.',
                    ),
                  if (sending || session.client?.hasData == true)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        sending ? 'Share library data' : 'Merge library data',
                      ),
                      subtitle: const Text(
                        'Playlists, likes, artist images, lyrics and play counts. Full shares include smart playlists and daily stats. Higher totals win.',
                      ),
                      value: session.includeData,
                      onChanged: (v) =>
                          setState(() => session.includeData = v == true),
                    ),
                  if (sending || session.missing.isNotEmpty)
                    TextField(
                      decoration: const InputDecoration(
                        labelText: 'Search songs, artists or albums',
                        prefixIcon: Icon(Icons.search),
                      ),
                      onChanged: (v) => setState(() => session.query = v),
                    ),
                  if (sending || session.missing.isNotEmpty)
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        TextButton(
                          onPressed: () => setState(
                            () => session.selected.addAll(
                              visible.map((r) => r.$1),
                            ),
                          ),
                          child: const Text('Select results'),
                        ),
                        TextButton(
                          onPressed: () => setState(session.selected.clear),
                          child: const Text('Clear'),
                        ),
                        if (sending)
                          PopupMenuButton<int>(
                            onSelected: (i) => setState(
                              () => session.selected.addAll(
                                lists[i].trackPaths.where(
                                  session.tracks
                                      .map((t) => t.path)
                                      .toSet()
                                      .contains,
                                ),
                              ),
                            ),
                            itemBuilder: (_) => [
                              for (final (i, p) in lists.indexed)
                                if (p.trackPaths.isNotEmpty)
                                  PopupMenuItem(value: i, child: Text(p.name)),
                            ],
                            child: const MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: Padding(
                                padding: EdgeInsets.all(12),
                                child: Text('Add from playlist'),
                              ),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
              SliverList.builder(
                itemCount: visible.length,
                itemBuilder: (_, i) {
                  final (id, name, detail) = visible[i];
                  return CheckboxListTile(
                    title: Text(name),
                    subtitle: detail.isEmpty ? null : Text(detail),
                    value: session.selected.contains(id),
                    onChanged: (v) => setState(() {
                      if (v == true) {
                        session.selected.add(id);
                      } else {
                        session.selected.remove(id);
                      }
                    }),
                  );
                },
              ),
            ],
          ),
        ),
        FilledButton(
          onPressed:
              session.selected.isEmpty &&
                  (sending || !session.includeData || session.matches.isEmpty)
              ? null
              : () => session.run(
                  sending ? session.share : session.download,
                  protect: true,
                ),
          child: Text(
            sending
                ? 'Share ${session.selected.length} songs'
                : session.selected.isEmpty && session.includeData
                ? 'Merge library data'
                : 'Receive ${session.selected.length} songs (${(bytes / 1048576).toStringAsFixed(1)} MB)',
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final server = session.host;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Device transfer'),
        actions: [
          if (session.step == _Step.review)
            TextButton(
              onPressed: () {
                session.stop();
                Navigator.pop(context);
              },
              child: const Text('Cancel'),
            ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 580),
            padding: const EdgeInsets.all(18),
            child: session.step == _Step.select || session.step == _Step.review
                ? selection(session.step == _Step.select)
                : ListView(
                    shrinkWrap: true,
                    children: [
                      if (session.step == _Step.start) ...[
                        Text(
                          'Copy music between devices',
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Connect both devices to the same network and open Device transfer on each. After pairing, you can leave this screen. Return here for progress or cancellation. Copy missing MP3s and optionally merge library data. Existing songs stay in place.',
                        ),
                        const SizedBox(height: 24),
                        FilledButton.icon(
                          icon: const Icon(Icons.upload),
                          label: const Text('Send music'),
                          onPressed: () => session.run(() async {
                            session.tracks = session.repo.tracks.toList();
                            await session.lists.initialized;
                            session.addresses = [
                              for (final n in await NetworkInterface.list(
                                type: InternetAddressType.IPv4,
                              ))
                                for (final a in n.addresses) a.address,
                            ];
                            if (session.addresses.isEmpty) {
                              throw const SocketException(
                                'No local network found',
                              );
                            }
                            session.ip = session.addresses.first;
                            session.step = _Step.select;
                            session.update();
                          }),
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.download),
                          label: const Text('Receive music'),
                          onPressed: () {
                            session.tracks = session.repo.tracks.toList();
                            setState(() => session.step = _Step.join);
                          },
                        ),
                      ] else if (session.step == _Step.join) ...[
                        if (Platform.isAndroid) ...[
                          FilledButton.icon(
                            onPressed: scan,
                            icon: const Icon(Icons.qr_code_scanner),
                            label: const Text('Scan sender QR code'),
                          ),
                          const SizedBox(height: 12),
                        ],
                        const Text(
                          'Enter the address and fingerprint shown on the sender.',
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: session.address,
                          decoration: const InputDecoration(
                            labelText: 'Address',
                            hintText: '192.168.1.10:54321',
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: session.pin,
                          decoration: const InputDecoration(
                            labelText: 'Certificate fingerprint',
                          ),
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: () =>
                              session.run(session.connect, protect: true),
                          child: const Text('Connect over HTTPS'),
                        ),
                      ] else ...[
                        if (session.code != null) ...[
                          Text(
                            'Allow this device? Only approve if the receiver shows ${session.code}. It will be able to download the selected songs${session.includeData ? ' and shared library data' : ''}.',
                          ),
                          FilledButton(
                            onPressed: () => session.answer(true),
                            child: const Text('Allow'),
                          ),
                          TextButton(
                            onPressed: () => session.answer(false),
                            child: const Text('Decline'),
                          ),
                        ] else if (session.step == _Step.host &&
                            server != null) ...[
                          Center(
                            child: QrImageView(
                              data:
                                  'tunomize:${session.ip}:${server.port}:${server.pin}',
                              size: 220,
                              backgroundColor: Colors.white,
                            ),
                          ),
                          SelectableText(
                            'Address  ${session.ip}:${server.port}\nFingerprint  ${server.pin.substring(0, 16)}',
                            textAlign: TextAlign.center,
                          ),
                        ] else if (session.step == _Step.working)
                          LinearProgressIndicator(value: session.progress),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 20),
                          child: Text(
                            session.status,
                            textAlign: TextAlign.center,
                          ),
                        ),
                        if (session.downloading)
                          FilledButton(
                            onPressed: () => setState(() {
                              if (session.pause == null) {
                                session.pause = Completer<void>();
                              } else {
                                session.pause!.complete();
                                session.pause = null;
                              }
                            }),
                            child: Text(
                              session.pause == null ? 'Pause' : 'Resume',
                            ),
                          ),
                        if (session.downloading) const SizedBox(height: 12),
                        if (session.active)
                          TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: const Text('Continue in background'),
                          ),
                        OutlinedButton(
                          onPressed: () {
                            session.stop();
                            Navigator.pop(context);
                          },
                          child: Text(
                            session.step == _Step.finished ? 'Done' : 'Cancel',
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
