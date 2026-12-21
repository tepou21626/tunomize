import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tunomize/domain/lyrics.dart';
import 'package:tunomize/data/services/lrclib.dart';
import 'lyrics_search.dart';
import '../player_view_model.dart';

class LyricsView extends StatefulWidget {
  const LyricsView(this.path, this.player, {super.key});
  final String path;
  final PlayerViewModel player;
  @override
  State<LyricsView> createState() => _LyricsViewState();
}

class _LyricsViewState extends State<LyricsView> {
  final scroll = ScrollController();
  List<Lyric>? lines;
  String? error;
  int active = -1;
  static const extent = 76.0;
  @override
  void initState() {
    super.initState();
    widget.player.activeTrackPosition.addListener(sync);
    load();
  }

  @override
  void dispose() {
    widget.player.activeTrackPosition.removeListener(sync);
    scroll.dispose();
    super.dispose();
  }

  Future<void> load({bool pick = false}) async {
    try {
      final Stream<List<int>> stream;
      if (pick) {
        final file = await FilePicker.pickFile(
          dialogTitle: 'Choose synced lyrics (.lrc)',
        );
        if (file == null) return;
        stream = file.readAsByteStream();
      } else {
        final base = widget.path.replaceFirst(RegExp(r'\.[^./\\]+$'), '');
        final file = File('$base.lrc');
        stream = (await file.exists() ? file : File('$base.LRC')).openRead();
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in stream) {
        if (bytes.length + chunk.length > 1024 * 1024) {
          throw const FormatException();
        }
        bytes.add(chunk);
      }
      final parsed = parseLyrics(utf8.decode(bytes.takeBytes()));
      if (parsed.isEmpty) throw const FormatException();
      if (mounted) display(parsed);
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is FormatException
              ? 'Choose a UTF-8 LRC file with timestamps (up to 1 MB).'
              : 'No readable .lrc file beside this song.',
        );
      }
    }
  }

  void display(List<Lyric> parsed) {
    setState(() {
      lines = parsed;
      error = null;
      active = -1;
    });
    if (scroll.hasClients) scroll.jumpTo(0);
    sync();
  }

  Future<void> search() async {
    final song = widget.player.selectedTrack.value;
    if (song == null) return;
    final parsed = await showDialog<List<Lyric>>(
      context: context,
      builder: (_) =>
          LyricsSearch('${song.title} ${song.artist}', LrcLib.shared),
    );
    if (mounted && parsed != null) display(parsed);
  }

  void sync() {
    if (lines == null) return;
    final next = lyricIndex(lines!, widget.player.activeTrackPosition.value);
    if (next == active) return;
    setState(() => active = next);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (scroll.hasClients) {
        scroll.animateTo(
          active < 0 ? 0 : active * extent,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final online = TextButton.icon(
      onPressed: search,
      icon: const Icon(Icons.search),
      label: const Text('Search online'),
    );
    if (error != null) {
      return Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(error!, textAlign: TextAlign.center),
              TextButton.icon(
                onPressed: () => load(pick: true),
                icon: const Icon(Icons.folder_open),
                label: const Text('Choose lyrics'),
              ),
              online,
            ],
          ),
        ),
      );
    }
    if (lines == null) return const Center(child: CircularProgressIndicator());
    final colors = Theme.of(context).colorScheme;
    return Column(
      children: [
        online,
        Expanded(
          child: LayoutBuilder(
            builder: (_, box) => ListView.builder(
              controller: scroll,
              itemExtent: extent,
              padding: EdgeInsets.symmetric(
                vertical: ((box.maxHeight - extent) / 2).clamp(
                  0,
                  double.infinity,
                ),
              ),
              itemCount: lines!.length,
              itemBuilder: (_, i) {
                final line = lines![i];
                return InkWell(
                  onTap: () => widget.player.seekTo(
                    line.time.isNegative ? Duration.zero : line.time,
                  ),
                  child: Center(
                    child: SingleChildScrollView(
                      child: Text(
                        line.text,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: i == active
                              ? FontWeight.bold
                              : FontWeight.normal,
                          color: i == active
                              ? colors.primary
                              : colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}
