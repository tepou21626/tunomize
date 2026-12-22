import 'dart:async';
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

class _DeviceTransferState extends State<DeviceTransferScreen> {
  _Step step = _Step.start;
  final address = TextEditingController(), pin = TextEditingController();
  TransferHost? host;
  TransferClient? client;
  Timer? expiry;
  Completer<void>? pause;
  bool downloading = false;
  String status = '', query = '', ip = '';
  List<String> addresses = [];
  List<Track> tracks = [];
  List<SharedSong> missing = [];
  final selected = <String>{};
  double? progress;
  bool cancelled = false;
  void update() {
    if (mounted) setState(() {});
  }

  void report(String message) {
    status = message;
    update();
  }

  void stop() {
    cancelled = true;
    pause?.complete();
    pause = null;
    expiry?.cancel();
    host?.close();
    client?.close();
  }

  @override
  void dispose() {
    stop();
    address.dispose();
    pin.dispose();
    super.dispose();
  }

  void check() {
    if (cancelled) throw const HttpException('Transfer cancelled.');
  }

  Future<void> run(Future<void> Function() action) async {
    step = _Step.working;
    report('Preparing transfer...');
    try {
      await action();
    } catch (e) {
      stop();
      step = _Step.finished;
      report('Transfer stopped. $e');
    }
  }

  Future<SongIndex> index(List<Track> values) => SongIndex.build(values, (i) {
    check();
    progress = i / values.length;
    report('Checking song ${i + 1} of ${values.length}');
  });
  Future<bool> approve(String code) async {
    if (!mounted || cancelled) return false;
    return await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Allow this device?'),
            content: Text(
              'Only allow if the receiver shows $code. It will be able to download the selected songs.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Decline'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Allow'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> share() async {
    final songs = await index(
      tracks.where((t) => selected.contains(t.path)).toList(),
    );
    check();
    if (songs.files.isEmpty) {
      throw const FileSystemException('No readable songs');
    }
    progress = null;
    report('Creating HTTPS session...');
    final server = await TransferHost.open(
      InternetAddress(ip),
      songs,
      approve,
      (message) {
        expiry?.cancel();
        if (message == 'Transfer complete.') step = _Step.finished;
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
    missing = remote.where((s) => !local.files.containsKey(s.hash)).toList();
    selected.addAll(missing.map((s) => s.hash));
    step = _Step.review;
    report(
      '${remote.length - missing.length} already in your library. ${missing.length} new songs.',
    );
    if (missing.isEmpty) {
      await peer.done();
      step = _Step.finished;
      update();
    }
  }

  Future<void> download() async {
    final settings = context.read<SettingsViewModel>();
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
      await client!.done();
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
    step = _Step.finished;
    report('Saved $saved songs to ${folder.path}.');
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
    address.text = '${fields[1]}:${fields[2]}';
    pin.text = fields.last;
    await run(connect);
  }

  Widget selection(bool sending) {
    final search = query.toLowerCase();
    final rows = sending
        ? [
            for (final t in tracks)
              (t.path, '${t.artist} - ${t.title}', t.album ?? ''),
          ]
        : [
            for (final s in missing)
              (s.hash, s.name, '${(s.size / 1048576).toStringAsFixed(1)} MB'),
          ];
    final visible = rows
        .where((r) => '${r.$2} ${r.$3}'.toLowerCase().contains(search))
        .toList();
    final bytes = missing
        .where((s) => selected.contains(s.hash))
        .fold<int>(0, (n, s) => n + s.size);
    final lists = context.read<PlaylistsRepository>().playlists;
    return Column(
      children: [
        if (sending)
          DropdownButton<String>(
            value: ip,
            isExpanded: true,
            items: [
              for (final a in addresses)
                DropdownMenuItem(value: a, child: Text('Share on $a')),
            ],
            onChanged: (a) => setState(() => ip = a!),
          )
        else
          Text('$status Save to Music/Tunomize and add it to the library.'),
        TextField(
          decoration: const InputDecoration(
            labelText: 'Search songs, artists or albums',
            prefixIcon: Icon(Icons.search),
          ),
          onChanged: (v) => setState(() => query = v),
        ),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            TextButton(
              onPressed: () =>
                  setState(() => selected.addAll(visible.map((r) => r.$1))),
              child: const Text('Select results'),
            ),
            TextButton(
              onPressed: () => setState(selected.clear),
              child: const Text('Clear'),
            ),
            if (sending)
              PopupMenuButton<int>(
                onSelected: (i) => setState(
                  () => selected.addAll(
                    lists[i].trackPaths.where(
                      tracks.map((t) => t.path).toSet().contains,
                    ),
                  ),
                ),
                itemBuilder: (_) => [
                  for (final (i, p) in lists.indexed)
                    if (p.trackPaths.isNotEmpty)
                      PopupMenuItem(value: i, child: Text(p.name)),
                ],
                child: const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('Add from playlist'),
                ),
              ),
          ],
        ),
        Expanded(
          child: ListView.builder(
            itemCount: visible.length,
            itemBuilder: (_, i) {
              final (id, name, detail) = visible[i];
              return CheckboxListTile(
                title: Text(name),
                subtitle: detail.isEmpty ? null : Text(detail),
                value: selected.contains(id),
                onChanged: (v) => setState(() {
                  if (v == true) {
                    selected.add(id);
                  } else {
                    selected.remove(id);
                  }
                }),
              );
            },
          ),
        ),
        FilledButton(
          onPressed: selected.isEmpty
              ? null
              : () => run(sending ? share : download),
          child: Text(
            sending
                ? 'Share ${selected.length} songs'
                : 'Receive ${selected.length} songs (${(bytes / 1048576).toStringAsFixed(1)} MB)',
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final server = host;
    return Scaffold(
      appBar: AppBar(title: const Text('Device transfer')),
      body: SafeArea(
        child: Center(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 580),
            padding: const EdgeInsets.all(18),
            child: step == _Step.select || step == _Step.review
                ? selection(step == _Step.select)
                : ListView(
                    shrinkWrap: true,
                    children: [
                      if (step == _Step.start) ...[
                        Text(
                          'Copy music between devices',
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Connect both devices to the same network and open Device transfer on each. Keep both apps open. Only missing MP3 files are copied. Existing songs stay in place.',
                        ),
                        const SizedBox(height: 24),
                        FilledButton.icon(
                          icon: const Icon(Icons.upload),
                          label: const Text('Send music'),
                          onPressed: () => run(() async {
                            tracks = context
                                .read<TracksRepository>()
                                .tracks
                                .toList();
                            await context
                                .read<PlaylistsRepository>()
                                .initialized;
                            addresses = [
                              for (final n in await NetworkInterface.list(
                                type: InternetAddressType.IPv4,
                              ))
                                for (final a in n.addresses) a.address,
                            ];
                            if (addresses.isEmpty) {
                              throw const SocketException(
                                'No local network found',
                              );
                            }
                            ip = addresses.first;
                            step = _Step.select;
                            update();
                          }),
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.download),
                          label: const Text('Receive music'),
                          onPressed: () {
                            tracks = context
                                .read<TracksRepository>()
                                .tracks
                                .toList();
                            setState(() => step = _Step.join);
                          },
                        ),
                      ] else if (step == _Step.join) ...[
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
                          controller: address,
                          decoration: const InputDecoration(
                            labelText: 'Address',
                            hintText: '192.168.1.10:54321',
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: pin,
                          decoration: const InputDecoration(
                            labelText: 'Certificate fingerprint',
                          ),
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: () => run(connect),
                          child: const Text('Connect over HTTPS'),
                        ),
                      ] else ...[
                        if (step == _Step.host && server != null) ...[
                          Center(
                            child: QrImageView(
                              data: 'tunomize:$ip:${server.port}:${server.pin}',
                              size: 220,
                              backgroundColor: Colors.white,
                            ),
                          ),
                          SelectableText(
                            'Address  $ip:${server.port}\nFingerprint  ${server.pin.substring(0, 16)}',
                            textAlign: TextAlign.center,
                          ),
                        ] else if (step == _Step.working)
                          LinearProgressIndicator(value: progress),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 20),
                          child: Text(status, textAlign: TextAlign.center),
                        ),
                        if (downloading)
                          FilledButton(
                            onPressed: () => setState(() {
                              if (pause == null) {
                                pause = Completer<void>();
                              } else {
                                pause!.complete();
                                pause = null;
                              }
                            }),
                            child: Text(pause == null ? 'Pause' : 'Resume'),
                          ),
                        if (downloading) const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: () => Navigator.pop(context),
                          child: Text(
                            step == _Step.finished ? 'Done' : 'Cancel',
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
