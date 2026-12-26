import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:tunomize/domain/models/playlist.dart';
import 'package:tunomize/domain/models/smart_rule.dart';
import 'package:tunomize/domain/models/track.dart';
import 'database_service.dart';

const backupLimit = 64 * 1024 * 1024;

Uint8List encodeLibrary(
  List<Track> tracks,
  List<Playlist> lists,
  List<Map<String, Object?>> days,
  Map<String, Object> settings,
) {
  final bytes = utf8.encode(
    jsonEncode({
      'format': 'tunomize',
      'version': 1,
      'created': DateTime.now().toUtc().toIso8601String(),
      'songs': [
        for (final t in tracks)
          {
            'path': t.path,
            'seconds': t.duration.inSeconds,
            'plays': t.playCount,
          },
      ],
      'playlists': [
        for (final p in lists)
          if (!p.isSystemPlaylist || p.isLikedSongs)
            {
              'name': p.name,
              'paths': p.rule == null ? p.trackPaths : const <String>[],
              'rule': p.rule?.encode(),
              'image': p.image == null ? null : base64Encode(p.image!),
            },
      ],
      'days': days,
      'settings': settings,
    }),
  );
  if (bytes.length > backupLimit) {
    throw const FormatException('Backup exceeds 64 MB.');
  }
  return bytes;
}

int _number(Object? value, {int max = 2147483647}) {
  if (value is! int || value < 0 || value > max) {
    throw const FormatException('Invalid number');
  }
  return value;
}

String _name(String path) =>
    path.replaceAll('\\', '/').split('/').last.toLowerCase();

class RestorePlan {
  RestorePlan._();
  final lists = <Playlist>[];
  final likes = <String>{};
  final counts = <String, int>{};
  late final Map<String, int> _incoming = Map.of(counts);
  final events = <String, ({String path, String day})>{};
  final missing = <String>{};
  final days = <Map<String, Object>>[];
  late final _dailyCounts = {
    for (final row in days) row['day'] as String: row['plays'] as int,
  };
  late final Map<String, dynamic> settings;
  late final DateTime created;
  int relocated = 0;
  int renamed = 0;

  factory RestorePlan.read(
    Uint8List bytes,
    List<Track> library,
    List<Playlist> current, {
    Map<String, String>? syncPaths,
  }) {
    if (bytes.length > backupLimit) {
      throw const FormatException('Backup exceeds 64 MB.');
    }
    try {
      final plan = RestorePlan._();
      final data = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      if (data['format'] != 'tunomize' || data['version'] != 1) {
        throw const FormatException();
      }
      plan.created = DateTime.parse(data['created'] as String).toLocal();
      plan.settings = data['settings'] as Map<String, dynamic>;
      final paths = {for (final song in library) song.path};
      final byName = <(String, int), List<String>>{};
      for (final song in library) {
        (byName[(_name(song.path), song.duration.inSeconds)] ??= []).add(
          song.path,
        );
      }
      final mapped = <String, String>{};
      final used = <String>{};
      final songs = data['songs'] as List;
      final sources = <(String, int), int>{};
      for (final row in songs) {
        final key = (_name(row['path'] as String), _number(row['seconds']));
        sources[key] = (sources[key] ?? 0) + 1;
      }
      for (final row in songs) {
        final path = row['path'] as String;
        final key = (_name(path), _number(row['seconds']));
        final plays = _number(row['plays']);
        String? target;
        if (syncPaths != null) {
          target = syncPaths[path];
        } else if (paths.contains(path)) {
          target = path;
        } else if (sources[key] == 1 &&
            byName[key]?.length == 1 &&
            key.$2 > 0) {
          target = byName[key]!.single;
          plan.relocated++;
        }
        if (target == null) {
          plan.missing.add(path);
        } else {
          if (!used.add(target)) throw const FormatException();
          mapped[path] = target;
          plan.counts[target] = plays;
        }
      }
      if (plan.settings.containsKey('events')) {
        final times = <String, int>{};
        for (final item in (plan.settings['events'] as List? ?? const [])) {
          final path = mapped[item[1]];
          if (path == null) continue;
          final id = item[0] as String, day = item[2] as String;
          if (!RegExp(r'^[a-f0-9]{32}$').hasMatch(id) ||
              !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(day) ||
              plan.events.containsKey(id)) {
            throw const FormatException();
          }
          times[path] = (times[path] ?? 0) + 1;
          if (times[path]! > plan.counts[path]!) {
            plan.counts[path] = times[path]!;
          }
          plan.events[id] = (path: path, day: day);
        }
      }
      final existing = {for (final p in current) p.name: p};
      final byLabel = {for (final p in current) p.name.toLowerCase(): p};
      final reserved = {
        Playlist.likedSongsName,
        Playlist.mostPlayedName,
        Playlist.mostRecentName,
      }.map((s) => s.toLowerCase()).toSet();
      for (final row in data['playlists'] as List) {
        final name = (row['name'] as String).trim();
        if (name.isEmpty) throw const FormatException();
        final paths = <String>{};
        for (final path in (row['paths'] as List).cast<String>()) {
          final target = mapped[path];
          if (target == null) {
            plan.missing.add(path);
          } else {
            paths.add(target);
          }
        }
        if (name == Playlist.likedSongsName) {
          plan.likes.addAll(paths);
          continue;
        }
        final rule = row['rule'] == null
            ? null
            : SmartRule.decode(row['rule'] as String);
        if (syncPaths != null &&
            rule == null &&
            paths.isEmpty &&
            (row['paths'] as List).isNotEmpty) {
          continue;
        }
        final image = row['image'] == null
            ? null
            : base64Decode(row['image'] as String);
        if ((image?.length ?? 0) > 8 * 1024 * 1024) {
          throw const FormatException();
        }
        var label = name;
        if (syncPaths != null && !reserved.contains(name.toLowerCase())) {
          final old = byLabel[name.toLowerCase()];
          if (old != null) {
            if (old.rule?.encode() == rule?.encode()) {
              plan.lists.add(
                Playlist(
                  id: old.id,
                  name: name,
                  trackPaths: paths.toList(),
                  image: image,
                  rule: rule,
                ),
              );
            }
            continue;
          }
        }
        var suffix = 1;
        while (existing.containsKey(label) ||
            reserved.contains(label.toLowerCase())) {
          final old = existing[label];
          if (old != null &&
              !old.isSystemPlaylist &&
              listEquals(old.image, image) &&
              old.rule?.encode() == rule?.encode() &&
              (rule != null || listEquals(old.trackPaths, paths.toList()))) {
            break;
          }
          label = '$name (restored ${suffix++})';
        }
        if (existing.containsKey(label)) continue;
        if (label != name) plan.renamed++;
        final p = Playlist(
          id: 0,
          name: label,
          rule: rule,
          image: image,
          trackPaths: paths.toList(),
        );
        existing[label] = p;
        plan.lists.add(p);
      }
      for (final row in data['days'] as List) {
        final day = row['day'] as String;
        if (DatabaseService.dayKey(DateTime.parse(day)) != day) {
          throw const FormatException();
        }
        plan.days.add({
          'day': day,
          'plays': _number(row['plays']),
          'millis': _number(row['millis']),
        });
      }
      return plan;
    } catch (_) {
      throw const FormatException('Invalid or unsupported Tunomize backup.');
    }
  }

  Future<void> merge(DatabaseService service) async {
    final db = await service.database;
    await db.transaction((txn) async {
      final batch = txn.batch();
      if (events.isNotEmpty) {
        final localDays = <String, int>{},
            remoteDays = <String, int>{},
            addedDays = <String, int>{};
        final known = <String>{};
        final local = <String, int>{},
            remote = <String, int>{},
            added = <String, int>{};
        for (final row in await txn.query('playEvents')) {
          known.add(row['id'] as String);
          final day = row['day'] as String;
          localDays[day] = (localDays[day] ?? 0) + 1;
          final path = row['path'] as String;
          local[path] = (local[path] ?? 0) + 1;
        }
        for (final entry in events.entries) {
          final path = entry.value.path;
          final day = entry.value.day;
          remoteDays[day] = (remoteDays[day] ?? 0) + 1;
          remote[path] = (remote[path] ?? 0) + 1;
          if (!known.add(entry.key)) continue;
          addedDays[day] = (addedDays[day] ?? 0) + 1;
          added[path] = (added[path] ?? 0) + 1;
          batch.insert('playEvents', {
            'id': entry.key,
            'path': path,
            'day': entry.value.day,
          });
        }
        // Union tagged plays and retain the larger pre-event history.
        if (days.isNotEmpty) {
          final totals = {
            for (final row in await txn.query('listeningDays'))
              row['day']: row['plays'] as int,
          };
          for (final day in days) {
            final key = day['day'] as String;
            final old = (totals[key] ?? 0) - (localDays[key] ?? 0);
            final incoming = _dailyCounts[key]! - (remoteDays[key] ?? 0);
            day['plays'] =
                (old > incoming ? old : incoming).clamp(0, 2147483647) +
                (localDays[key] ?? 0) +
                (addedDays[key] ?? 0);
          }
        }
        for (final row in await txn.rawQuery(
          'SELECT path,playCount FROM tracks JOIN trackMetadata ON tracks.id=trackMetadata.trackId',
        )) {
          final path = row['path'] as String;
          if (!remote.containsKey(path)) continue;
          final before = (row['playCount'] as int? ?? 0) - (local[path] ?? 0);
          final incoming = _incoming[path]! - remote[path]!;
          counts[path] =
              (before > incoming ? before : incoming) +
              (local[path] ?? 0) +
              (added[path] ?? 0);
        }
      }
      void append(int id, Iterable<String> paths, int position) {
        for (final path in paths) {
          batch.insert('playlist_tracks', {
            'playlistId': id,
            'trackPath': path,
            'position': position++,
          });
        }
      }

      for (final p in lists) {
        if (p.id != 0) {
          final before = await txn.query(
            'playlist_tracks',
            where: 'playlistId=?',
            whereArgs: [p.id],
            orderBy: 'position',
          );
          final known = before.map((r) => r['trackPath']).toSet();
          append(
            p.id,
            p.trackPaths.where((path) => !known.contains(path)),
            before.isEmpty ? 0 : (before.last['position'] as int) + 1,
          );
          if (p.image != null) {
            batch.update(
              'playlists',
              {'image': p.image},
              where: 'id=? AND image IS NULL',
              whereArgs: [p.id],
            );
          }
          continue;
        }
        final id = await txn.insert('playlists', {
          'name': p.name,
          'smartRule': p.rule?.encode(),
          'image': p.image,
        });
        append(id, p.trackPaths, 0);
      }
      if (likes.isNotEmpty) {
        final id =
            (await txn.query(
                  'playlists',
                  columns: ['id'],
                  where: 'name=?',
                  whereArgs: [Playlist.likedSongsName],
                )).single['id']
                as int;
        final before = await txn.query(
          'playlist_tracks',
          where: 'playlistId=?',
          whereArgs: [id],
          orderBy: 'position',
        );
        final liked = before.map((r) => r['trackPath'] as String).toSet();
        append(
          id,
          likes.difference(liked),
          before.isEmpty ? 0 : (before.last['position'] as int) + 1,
        );
      }
      for (final e in counts.entries) {
        if (e.value > 0) {
          batch.rawInsert(
            'INSERT OR IGNORE INTO trackMetadata(trackId,playCount) SELECT id,? FROM tracks WHERE path=?',
            [e.value, e.key],
          );
          batch.rawUpdate(
            'UPDATE trackMetadata SET playCount=MAX(playCount,?) WHERE trackId=(SELECT id FROM tracks WHERE path=?)',
            [e.value, e.key],
          );
        }
      }
      for (final day in days) {
        batch.rawInsert('INSERT OR IGNORE INTO listeningDays(day) VALUES (?)', [
          day['day'],
        ]);
        batch.rawUpdate(
          'UPDATE listeningDays SET millis=MAX(millis,?),plays=MAX(plays,?) WHERE day=?',
          [day['millis'], day['plays'], day['day']],
        );
      }
      await batch.commit(noResult: true);
    });
  }
}
