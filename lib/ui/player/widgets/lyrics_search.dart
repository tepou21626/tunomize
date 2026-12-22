import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:tunomize/data/services/lrclib.dart';

class LyricsSearch extends StatefulWidget {
  const LyricsSearch(this.query, this.api, {super.key});
  final String query;
  final LrcLib api;
  @override
  State<LyricsSearch> createState() => _LyricsSearchState();
}

class _LyricsSearchState extends State<LyricsSearch> {
  late final input = TextEditingController(text: widget.query);
  List<LyricsMatch> results = [];
  String? message;
  bool busy = false;
  Timer? timer;
  @override
  void initState() {
    super.initState();
    countdown();
  }

  void countdown() {
    if (widget.api.cooldown == null) return;
    timer?.cancel();
    timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (widget.api.cooldown == null) t.cancel();
      setState(() {});
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    input.dispose();
    super.dispose();
  }

  Future<void> request([int? id]) async {
    if (busy || widget.api.cooldown != null) return;
    if (id == null && input.text.trim().isEmpty) {
      setState(() => message = 'Enter a song title or artist.');
      return;
    }
    setState(() {
      busy = true;
      message = null;
      if (id == null) results = [];
    });
    try {
      if (id != null) {
        final lines = await widget.api.fetch(id);
        if (mounted) Navigator.pop(context, lines);
      } else {
        results = await widget.api.search(input.text);
        if (results.isEmpty) {
          message =
              'No synced lyrics found. Try a shorter title or another artist.';
        }
      }
    } on LyricsError catch (e) {
      if (!mounted) return;
      if (widget.api.cooldown == null) {
        message = e.message;
      } else {
        countdown();
      }
    } catch (_) {
      message = 'Could not load lyrics from LRCLIB. Please try again.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final warning = widget.api.cooldown ?? message;
    final ready = !busy && widget.api.cooldown == null;
    return AlertDialog(
      scrollable: true,
      title: const Text('Search LRCLIB'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: input,
              enabled: !busy,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => request(),
              decoration: const InputDecoration(
                labelText: 'Song title or artist',
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Search sends this text to LRCLIB. If no lyrics are attached, selecting a version saves it automatically. Use Save LRC to replace existing lyrics.',
            ),
            const SizedBox(height: 12),
            if (busy) const LinearProgressIndicator(),
            if (warning != null)
              Semantics(
                liveRegion: true,
                child: Text(
                  warning,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            for (final result in results)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(result.title),
                subtitle: Text(
                  [
                    result.artist,
                    result.album,
                    if (result.seconds > 0)
                      '${result.seconds ~/ 60}:${(result.seconds % 60).toString().padLeft(2, '0')}',
                  ].where((s) => s.isNotEmpty).join(' • '),
                ),
                enabled: ready,
                onTap: () => request(result.id),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: ready ? () => request() : null,
          child: const Text('Search'),
        ),
      ],
    );
  }
}
