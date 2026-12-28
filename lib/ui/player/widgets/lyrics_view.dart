import 'package:tunomize/ui/core/playback_motion.dart';
import 'package:tunomize/data/services/options.dart';
import 'dart:io';
import 'dart:convert';
import 'package:tunomize/data/services/lyrics_file.dart';
import 'clips_dialog.dart';
import 'lyrics_editor.dart';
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
  late final files = LyricsFile(widget.path);
  LyricsDocument? document;
  List<Lyric>? get lines => document?.lines;
  bool saving = false;
  String? error;
  int active = -1;
  static const extent = 76.0;
  @override
  void initState() {
    super.initState();
    options.addListener(_refresh);
    widget.player.sourcePosition.addListener(sync);
    load();
  }

  @override
  void dispose() {
    options.removeListener(_refresh);
    awakeLyrics.remove(this);
    syncWake();
    widget.player.sourcePosition.removeListener(sync);
    scroll.dispose();
    super.dispose();
  }

  void _refresh() {
    setState(() {});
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
        stream = (await files.target()).openRead();
      }
      final parsed = await LyricsFile.read(stream);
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

  void display(LyricsDocument parsed) {
    setState(() {
      document = parsed;
      error = null;
      active = -1;
    });
    if (scroll.hasClients) scroll.jumpTo(0);
    sync();
  }

  Future<void> search() async {
    final song = widget.player.selectedTrack.value;
    if (song == null) return;
    final parsed = await showDialog<LyricsDocument>(
      context: context,
      builder: (_) =>
          LyricsSearch('${song.title} ${song.artist}', LrcLib.shared),
    );
    if (!mounted || parsed == null) return;
    final hadLyrics = document != null;
    display(parsed);
    if (!hadLyrics) await save(createOnly: true);
  }

  Future<void> edit() async {
    final result = await showDialog<LyricsDocument>(
      context: context,
      barrierDismissible: false,
      builder: (_) => LyricsEditor(document?.source ?? ''),
    );
    if (mounted && result != null) display(result);
  }

  void message(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> save({bool export = false, bool createOnly = false}) async {
    final current = document!;
    setState(() => saving = true);
    try {
      if (export) {
        final uri = await FilePicker.saveFile(
          fileName: files.name,
          dialogTitle: 'Save LRC as',
          mimeType: 'application/octet-stream',
          bytes: utf8.encode(current.source),
        );
        if (uri != null) message('Saved lyrics to $uri');
        return;
      }
      final target = await files.target();
      final replace = await target.exists();
      if (!mounted) return;
      if (replace) {
        if (createOnly) {
          message('Lyrics file already exists. Use Save LRC to replace it.');
          return;
        }
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Replace saved lyrics?'),
            content: Text('This replaces the saved lyrics for ${files.name}.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Replace'),
              ),
            ],
          ),
        );
        if (confirmed != true || !mounted) return;
      }
      final local = Platform.isAndroid ? await files.privateCopy() : null;
      try {
        await LyricsFile.write(target, current, replace: replace);
        message(
          target.path == local?.path
              ? 'Saved offline in Tunomize.'
              : 'Saved ${files.name} beside the song.',
        );
      } on FileSystemException {
        if (local == null || target.path == local.path) rethrow;
        await LyricsFile.write(local, current, replace: false);
        message(
          'Music folder unavailable. Saved offline in Tunomize. Use Save as to export a copy.',
        );
      }
    } catch (_) {
      message(
        export
            ? 'Could not export lyrics. Check folder permissions and available space.'
            : 'Could not save lyrics. Try Save as to choose another folder.',
      );
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  void sync() {
    if (lines == null) return;
    final next = lyricIndex(lines!, widget.player.sourcePosition.value);
    if (next == active) return;
    setState(() => active = next);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (scroll.hasClients) {
        if (motionDuration(context) == Duration.zero) {
          scroll.jumpTo(active < 0 ? 0 : active * extent);
          return;
        }
        scroll.animateTo(
          active < 0 ? 0 : active * extent,
          duration: motionDuration(context, 240),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (document != null &&
        ModalRoute.isCurrentOf(context) != false &&
        TickerMode.valuesOf(context).enabled) {
      awakeLyrics.add(this);
    } else {
      awakeLyrics.remove(this);
    }
    syncWake();
    final online = TextButton.icon(
      onPressed: saving || Option.offline.enabled ? null : search,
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
              TextButton.icon(
                onPressed: edit,
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Create lyrics'),
              ),
            ],
          ),
        ),
      );
    }
    if (lines == null) return const Center(child: CircularProgressIndicator());
    final colors = Theme.of(context).colorScheme;
    return Column(
      children: [
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            IconButton(
              tooltip: 'Search online',
              onPressed: saving || Option.offline.enabled ? null : search,
              icon: const Icon(Icons.search),
            ),
            IconButton(
              tooltip: 'Edit LRC',
              onPressed: saving ? null : edit,
              icon: const Icon(Icons.edit_outlined),
            ),
            FilledButton.tonalIcon(
              onPressed: saving ? null : save,
              icon: const Icon(Icons.save_outlined),
              label: const Text('Save LRC'),
            ),
            IconButton(
              tooltip: 'Save as',
              onPressed: saving ? null : () => save(export: true),
              icon: const Icon(Icons.save_as_outlined),
            ),
          ],
        ),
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
                  mouseCursor: WidgetStateMouseCursor.clickable,
                  onLongPress: () =>
                      clipLyrics(context, widget.path, lines!, i),
                  onTap: () => widget.player.seekSource(
                    line.time.isNegative ? Duration.zero : line.time,
                  ),
                  child: Center(
                    child: SingleChildScrollView(
                      child: Text(
                        line.text,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: Option.highlight.enabled && i == active
                              ? FontWeight.bold
                              : FontWeight.normal,
                          color: Option.highlight.enabled && i == active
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
