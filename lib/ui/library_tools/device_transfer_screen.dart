import 'package:tunomize/ui/core/section_title.dart';
import 'package:tunomize/ui/core/library_panel.dart';
import 'package:tunomize/ui/core/library_page.dart';
import 'dart:async';
import 'package:tunomize/ui/core/edit_track_dialog_widget.dart';
import 'dart:convert';
import 'package:tunomize/data/repositories/playback_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
    : player = context.read<PlaybackRepository?>(),
      db = context.read<DatabaseService>(),
      lists = context.read<PlaylistsRepository>(),
      log = context.read<ListeningLog>(),
      repo = context.read<TracksRepository>(),
      artists = context.read<ArtistsRepository>(),
      settings = context.read<SettingsViewModel>();
  final DatabaseService db;
  final PlaybackRepository? player;
  bool handoff = false;
  bool hasQueue = false;
  bool shareDeletions = false;
  final deletionMatches = <String, Track>{};
  final nearby = <String>{};
  String? previous;
  RawDatagramSocket? discovery;
  Timer? announce;
  static const port = 45678;
  void closeDiscovery() {
    announce?.cancel();
    discovery?.close();
    discovery = null;
  }

  Future<void> advertise(int serverPort) async {
    try {
      final socket = await RawDatagramSocket.bind(InternetAddress(ip), 0);
      if (cancelled || step != _Step.host) {
        socket.close();
        return;
      }
      discovery = socket;
      socket.broadcastEnabled = true;
      announce = Timer.periodic(const Duration(seconds: 2), (_) {
        try {
          socket.send(
            ascii.encode('tunomize-v1:$serverPort'),
            InternetAddress('255.255.255.255'),
            port,
          );
        } on SocketException {
          closeDiscovery();
        }
      });
    } catch (_) {
      closeDiscovery();
    }
  }

  Future<void> listenNearby() async {
    try {
      previous = await SharedPreferencesAsync().getString('transfer.lastIp');
      final socket = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        port,
      );
      if (cancelled || step != _Step.join) {
        socket.close();
        return;
      }
      discovery = socket;
      socket.listen((event) {
        if (event != RawSocketEvent.read) return;
        final packet = socket.receive();
        if (packet == null || packet.data.length > 32 || nearby.length >= 12) {
          return;
        }
        final match = RegExp(
          r'^tunomize-v1:(\d{1,5})$',
        ).firstMatch(String.fromCharCodes(packet.data));
        if (match != null &&
            nearby.add('${packet.address.address}:${match[1]}')) {
          update();
        }
      }, onError: (Object _) => closeDiscovery());
    } catch (_) {
      closeDiscovery();
    }
  }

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
  bool twoWay = false;
  bool returning = false;
  bool replaceExisting = false;
  Map<String, File> targets = {};
  Uint8List? manifest;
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
    closeDiscovery();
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
    if (allowed) closeDiscovery();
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
        shareDeletions: shareDeletions,
        queue: handoff ? player?.queue ?? [] : [],
        current: player?.currentIndex.value,
        positionMs: player?.activeTrackPosition.value.inMilliseconds ?? 0,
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
    if (twoWay &&
        includeData &&
        tracks.every((t) => selected.contains(t.path))) {
      server.returnTransfer = (peer) {
        if (cancelled) {
          peer.close();
          return;
        }
        returning = true;
        expiry?.cancel();
        client = peer;
        selected.clear();
        unawaited(
          run(() async {
            await compare(peer);
            if (step == _Step.review) await download();
          }),
        );
      };
    }
    step = _Step.host;
    unawaited(advertise(server.port));
    expiry = Timer(const Duration(minutes: 5), () {
      stop();
      step = _Step.finished;
      report('Pairing expired. Start a new transfer.');
    });
    report('Sharing ${songs.files.length} songs. Pair within 5 minutes.');
  }

  Future<void> connect() async {
    closeDiscovery();
    final peer = TransferClient(
      address.text.trim(),
      pin.text.trim().toLowerCase(),
    );
    client = peer;
    report('Confirm ${peer.code} on the sending device.');
    await compare(peer);
  }

  Future<void> compare(TransferClient peer) async {
    final remote = await peer.library();
    if (!returning) {
      try {
        await SharedPreferencesAsync().setString(
          'transfer.lastIp',
          peer.address.split(':').first,
        );
      } catch (_) {}
    }
    check();
    final sizes = remote.map((s) => s.size).toSet();
    final removed = <String>{};
    if (peer.hasData) {
      manifest = await peer.data('manifest', backupLimit);
      final info = jsonDecode(utf8.decode(manifest!))['settings'] as Map;
      hasQueue = info['queue'] is Map;
      if (!returning) {
        for (final entry in info['removed'] as List? ?? const []) {
          removed.add(entry[0] as String);
          sizes.add(entry[1] as int);
        }
      }
      check();
    }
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
      if (removed.contains(e.key) && !ids.contains(e.key)) {
        deletionMatches[e.key] = byPath[e.value.path]!;
      }
    }
    missing = remote.where((s) => !local.files.containsKey(s.hash)).toList();
    if (returning && !peer.hasData) {
      throw const FormatException('Missing return library');
    }
    if (!returning) {
      targets = replacementTargets(remote, tracks, [
        ...matches.values,
        ...deletionMatches.values,
      ]);
    }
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
      final sync = LibrarySync.read(manifest!, matches, lists.playlists);
      await log.flush();
      check();
      await sync.plan.merge(db);
      repo.mergePlayCounts(sync.plan.counts);
      final queue = sync.plan.settings['queue'];
      if (!returning &&
          handoff &&
          player != null &&
          queue is Map &&
          queue['songs'] is List &&
          queue['index'] is int &&
          queue['position'] is int) {
        final songs = queue['songs'] as List;
        final index = queue['index'] as int;
        if (index >= 0 &&
            index < songs.length &&
            matches.containsKey(songs[index])) {
          final tracks = songs
              .map((id) => matches[id])
              .whereType<Track>()
              .toList();
          final target = songs.take(index).where(matches.containsKey).length;
          await player!.acceptQueue(
            tracks,
            target,
            Duration(
              milliseconds: (queue['position'] as int).clamp(0, 604800000),
            ),
          );
          message += ' Restored the queue paused.';
        }
      }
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
    if (!returning &&
        twoWay &&
        includeData &&
        client!.canReturn &&
        missing.every((s) => selected.contains(s.hash))) {
      final peer = client!;
      final local = peer.localAddress;
      if (local == null) {
        throw const SocketException('No local address for return transfer');
      }
      report('Preparing the return library...');
      final all = repo.tracks
          .where((t) => t.path.toLowerCase().endsWith('.mp3'))
          .toList();
      final songs = await index(all);
      await shareLibraryData(
        songs,
        all,
        lists.playlists,
        db,
        await log.days(),
        full: true,
      );
      check();
      final reverse = await TransferHost.open(
        local,
        songs,
        (_) async => false,
        (text) {
          if (cancelled) return;
          if (text == 'Transfer complete.') {
            step = _Step.finished;
            expiry?.cancel();
            end();
            report('$message Two-way sync complete.');
          } else {
            report(text);
          }
        },
      );
      if (cancelled) {
        await reverse.close();
        return;
      }
      host = reverse;
      step = _Step.host;
      expiry = Timer(const Duration(minutes: 30), () {
        stop();
        step = _Step.finished;
        report('Return transfer expired.');
      });
      report('$message Waiting for the other device to finish syncing.');
      await peer.done(reverse: reverse);
      peer.close();
      return;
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
    var added = false;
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
            final target = replaceExisting ? targets[song.hash] : null;
            if (target != null) {
              try {
                await replaceSong(source, target, song);
              } on FileSystemException catch (error) {
                if (!scoped ||
                    ![1, 13].contains(error.osError?.errorCode) ||
                    await const MethodChannel(
                          'tunomize/write',
                        ).invokeMethod<bool>('requestWrite', target.path) !=
                        true) {
                  rethrow;
                }
                check();
                await replaceSong(source, target, song);
              }
            } else if (scoped) {
              await const MethodChannel('tunomize/media').invokeMethod<void>(
                'publishSong',
                {'path': source.path, 'name': song.filename},
              );
            } else {
              await saveSong(source, folder, song);
            }
            if (target == null) added = true;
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
        if (!added ||
            dirs.any(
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
                    Text('${session.status} New copies go to Music/Tunomize.'),
                  if (sending || session.client?.hasData == true)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        sending ? 'Share library data' : 'Merge library data',
                      ),
                      subtitle: const Text(
                        'Playlists, likes, artist images, lyrics, dated plays and counts. Full shares include smart playlists and daily stats.',
                      ),
                      value: session.includeData,
                      onChanged: (v) =>
                          setState(() => session.includeData = v == true),
                    ),
                  if (sending &&
                      session.includeData &&
                      session.selected.length == session.tracks.length)
                    CheckboxListTile(
                      title: const Text('Share deletion history'),
                      subtitle: const Text(
                        'Send content IDs of MP3s deleted in Tunomize. Each matching file requires separate confirmation on the receiver.',
                      ),
                      value: session.shareDeletions,
                      onChanged: (v) =>
                          setState(() => session.shareDeletions = v == true),
                    ),
                  if (!sending &&
                      session.includeData &&
                      session.player != null &&
                      session.deletionMatches.isNotEmpty)
                    ExpansionTile(
                      title: Text(
                        'Deleted on sender (${session.deletionMatches.length})',
                      ),
                      subtitle: const Text(
                        'Kept here unless you confirm each deletion.',
                      ),
                      children: [
                        for (final entry in session.deletionMatches.entries)
                          ListTile(
                            title: Text(entry.value.title),
                            subtitle: Text(entry.value.path),
                            trailing: const Icon(Icons.delete_outline),
                            onTap: () async {
                              if (await confirmFileDeletion(
                                        context,
                                        entry.value,
                                      ) !=
                                      true ||
                                  !mounted) {
                                return;
                              }
                              try {
                                final fresh = await SongIndex.build([
                                  entry.value,
                                ], (_) {});
                                if (!mounted || session.step != _Step.review) {
                                  return;
                                }
                                if (!fresh.files.containsKey(entry.key) ||
                                    !await session.player!.deleteFile(
                                      entry.value,
                                    )) {
                                  throw const FileSystemException();
                                }
                                if (mounted) {
                                  setState(
                                    () => session.deletionMatches.remove(
                                      entry.key,
                                    ),
                                  );
                                }
                              } catch (_) {
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'File changed or could not be deleted.',
                                      ),
                                    ),
                                  );
                                }
                              }
                            },
                          ),
                      ],
                    ),
                  if (session.includeData &&
                      session.player != null &&
                      (sending
                          ? session.player!.currentTrack.value != null
                          : session.hasQueue))
                    CheckboxListTile(
                      title: Text(
                        sending
                            ? 'Share current queue and position'
                            : 'Replace my queue and pause playback',
                      ),
                      value: session.handoff,
                      onChanged: (v) =>
                          setState(() => session.handoff = v == true),
                    ),
                  if (session.includeData &&
                      (sending
                          ? session.tracks.every(
                              (t) => session.selected.contains(t.path),
                            )
                          : session.client?.canReturn == true &&
                                session.missing.every(
                                  (s) => session.selected.contains(s.hash),
                                )))
                    CheckboxListTile(
                      title: const Text('Two-way sync'),
                      subtitle: const Text(
                        'Exchange all MP3s and library data with this device after approval. Both devices must opt in. No automatic deletions.',
                      ),
                      value: session.twoWay,
                      onChanged: (v) =>
                          setState(() => session.twoWay = v == true),
                    ),
                  if (!sending &&
                      session.includeData &&
                      session.manifest != null)
                    Builder(
                      builder: (_) {
                        try {
                          final plan = LibrarySync.read(session.manifest!, {
                            ...session.matches,
                            for (final s in session.missing)
                              if (session.selected.contains(s.hash))
                                s.hash: Track(
                                  path: s.hash,
                                  title: '',
                                  artist: '',
                                  duration: Duration.zero,
                                ),
                          }, session.lists.playlists).plan;
                          return Text(
                            'Merge preview · ${plan.counts.length} songs, ${plan.likes.length} likes, ${plan.lists.length} playlists and ${plan.events.length} dated plays. ${plan.missing.length} unmatched. Existing likes are kept.',
                          );
                        } on FormatException {
                          return const Text(
                            'Cannot preview this library. Turn off merging to copy songs only.',
                          );
                        }
                      },
                    ),
                  if (!sending && session.targets.isNotEmpty)
                    CheckboxListTile(
                      title: const Text('Replace matching MP3s'),
                      subtitle: const Text(
                        'Replace audio and tags at the paths shown below. Matches use filename or title and artist. Uncheck a song to skip it. Ambiguous matches save as copies.',
                      ),
                      value: session.replaceExisting,
                      onChanged: (v) =>
                          setState(() => session.replaceExisting = v == true),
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
                    subtitle: session.targets.containsKey(id)
                        ? Text(
                            '$detail\n${session.replaceExisting ? "Replace" : "Keep"} ${session.targets[id]!.path}',
                          )
                        : detail.isEmpty
                        ? null
                        : Text(detail),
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
    return LibraryPage(
      icon: Icons.devices,
      title: 'Device transfer',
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
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: LibraryPanel(
              child: Container(
                constraints: const BoxConstraints(maxWidth: 580),
                padding: const EdgeInsets.all(18),
                child:
                    session.step == _Step.select || session.step == _Step.review
                    ? selection(session.step == _Step.select)
                    : ListView(
                        shrinkWrap: true,
                        children: [
                          if (session.step == _Step.start) ...[
                            const SectionTitle(
                              'Copy music between devices',
                              Icons.swap_horiz_rounded,
                              alternate: true,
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
                                session.tracks = session.repo.tracks
                                    .where(
                                      (t) =>
                                          t.path.toLowerCase().endsWith('.mp3'),
                                    )
                                    .toList();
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
                                unawaited(session.listenNearby());
                              },
                            ),
                          ] else if (session.step == _Step.join) ...[
                            const SectionTitle(
                              'Receive music',
                              Icons.download_rounded,
                            ),
                            const SizedBox(height: 16),
                            for (final peer in session.nearby)
                              ListTile(
                                leading: const Icon(Icons.devices),
                                title: Text(peer),
                                subtitle: Text(
                                  peer.split(':').first == session.previous
                                      ? 'Previously used address · Verify fingerprint'
                                      : 'Nearby sender · Verify fingerprint',
                                ),
                                onTap: () {
                                  session.address.text = peer;
                                  session.pin.clear();
                                },
                              ),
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
                                session.client == null &&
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
                                session.step == _Step.finished
                                    ? 'Done'
                                    : 'Cancel',
                              ),
                            ),
                          ],
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
