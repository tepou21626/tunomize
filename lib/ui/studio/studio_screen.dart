import 'package:tunomize/ui/core/overflow_label.dart';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/data/services/studio_preview.dart';
import 'package:tunomize/data/services/mp3_gain.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/core/track_artwork_widget.dart';
import 'package:tunomize/ui/core/track_search_dialog.dart';

class StudioScreen extends StatefulWidget {
  const StudioScreen({super.key});

  @override
  State<StudioScreen> createState() => _StudioScreenState();
}

class _StudioScreenState extends State<StudioScreen>
    with WidgetsBindingObserver {
  Track? _track;
  int _steps = 0;
  bool _busy = false;
  String? _message;
  StudioPreview? _preview;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _preview?.pause();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _preview?.reset();
    super.dispose();
  }

  void _togglePreview() {
    final preview = _preview ??= context.read<StudioPreview>();
    if (preview.active) {
      preview.pause();
    } else {
      preview.play(_track!.path, _steps);
    }
    setState(() => _message = null);
  }

  String get _gain =>
      '${_steps > 0 ? "+" : ""}${(_steps * 1.5).toStringAsFixed(1)} dB';

  Future<void> _select() async {
    _preview?.pause();
    final song = await showDialog<Track>(
      context: context,
      builder: (_) => const TrackSearchDialog(selectOnly: true),
    );
    if (song == null || !mounted) return;
    _preview?.reset();
    _preview = null;
    setState(() {
      _track = song;
      _steps = 0;
      _message = null;
    });
  }

  void _change(int value) => setState(() {
    if (value == _steps) return;
    _steps = value;
    _preview?.play(_track!.path, value, adjusting: true);
    _message = null;
  });

  Future<void> _export() async {
    _preview?.pause();
    final path = _track!.path;
    final source = File(path).uri.pathSegments.last;
    final name = source.replaceFirst(
      RegExp(r'\.mp3$', caseSensitive: false),
      '',
    );
    setState(() {
      _busy = true;
      _message = null;
    });
    String? message;
    try {
      final audio = await renderMp3(path, _steps);
      if (!mounted) return;
      final result = await FilePicker.saveFile(
        fileName: '$name ($_gain).mp3',
        mimeType: 'audio/mpeg',
        dialogTitle: 'Save adjusted MP3',
        bytes: audio,
      );
      if (result != null) message = 'MP3 saved at $_gain.';
    } on FormatException catch (error) {
      message = error.message;
    } on FileSystemException {
      message =
          'Could not access the file. Check the song and folder permissions.';
    } catch (_) {
      message = 'Could not save the MP3. Try another location.';
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _message = message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final song = _track;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Studio',
                style: theme.textTheme.headlineLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 16),
              Card(
                color: colors.primaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      if (song == null) ...[
                        Icon(
                          Icons.graphic_eq_rounded,
                          size: 64,
                          color: colors.onPrimaryContainer,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Adjust MP3 volume',
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: colors.onPrimaryContainer,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Choose a song to make it quieter or louder and save a new MP3.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: colors.onPrimaryContainer),
                        ),
                      ] else
                        Row(
                          children: [
                            TrackArtworkWidget(
                              key: ValueKey(song.path),
                              track: song,
                              colorIndex: 0,
                              size: 72,
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  OverflowLabel(
                                    song.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleLarge?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: colors.onPrimaryContainer,
                                    ),
                                  ),
                                  OverflowLabel(
                                    song.artist,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: colors.onPrimaryContainer,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: _busy ? null : _select,
                        icon: const Icon(Icons.search_rounded),
                        label: Text(
                          song == null ? 'Select a song' : 'Change song',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (song != null) ...[
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Volume change',
                                style: theme.textTheme.titleMedium,
                              ),
                            ),
                            TextButton(
                              onPressed: _busy || _steps == 0
                                  ? null
                                  : () => _change(0),
                              child: const Text('Reset'),
                            ),
                          ],
                        ),
                        Text(
                          _gain,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.headlineMedium?.copyWith(
                            color: colors.primary,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Row(
                          children: [
                            IconButton(
                              tooltip: 'Quieter',
                              onPressed: _busy || _steps == -8
                                  ? null
                                  : () => _change(_steps - 1),
                              icon: const Icon(Icons.volume_down_rounded),
                            ),
                            Expanded(
                              child: Slider(
                                min: -8,
                                max: 8,
                                divisions: 16,
                                value: _steps.toDouble(),
                                semanticFormatterCallback: (value) =>
                                    '${value * 1.5} decibels',
                                onChanged: _busy
                                    ? null
                                    : (value) => _change(value.round()),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Louder',
                              onPressed: _busy || _steps == 8
                                  ? null
                                  : () => _change(_steps + 1),
                              icon: const Icon(Icons.volume_up_rounded),
                            ),
                          ],
                        ),
                        Text(
                          _steps > 0
                              ? 'Boosting a loud recording can cause distortion.'
                              : 'Adjust in 1.5 dB steps, from −12 to +12 dB.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 16),
                        if (_preview case final preview?)
                          ListenableBuilder(
                            listenable: preview,
                            builder: (_, _) => _PreviewControls(
                              preview: preview,
                              toggle: _togglePreview,
                              enabled: !_busy,
                              duration: song.duration,
                            ),
                          )
                        else
                          FilledButton.tonalIcon(
                            onPressed: _busy ? null : _togglePreview,
                            icon: const Icon(Icons.play_arrow_rounded),
                            label: const Text('Play preview'),
                          ),
                        const SizedBox(height: 8),
                        FilledButton.icon(
                          onPressed: _busy || _steps == 0 ? null : _export,
                          icon: const Icon(Icons.save_alt_rounded),
                          label: const Text('Save MP3 copy'),
                        ),
                        const SizedBox(height: 8),
                        if (_busy) const LinearProgressIndicator(),
                        Text(
                          _message ??
                              'Choose a new filename to keep the original.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _PreviewControls extends StatelessWidget {
  const _PreviewControls({
    required this.preview,
    required this.toggle,
    required this.enabled,
    required this.duration,
  });
  final StudioPreview preview;
  final VoidCallback toggle;
  final bool enabled;
  final Duration duration;

  String _time(Duration d) =>
      '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final length = preview.duration ?? duration;
    final max = length.inMilliseconds.toDouble();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (preview.loading)
          const LinearProgressIndicator()
        else if (max > 0)
          StreamBuilder<Duration>(
            stream: preview.positions,
            builder: (_, snapshot) {
              final current = preview.active
                  ? snapshot.data ?? preview.position
                  : preview.position;
              return Row(
                children: [
                  Text(_time(current)),
                  Expanded(
                    child: Slider(
                      value: current.inMilliseconds.toDouble().clamp(0.0, max),
                      max: max,
                      semanticFormatterCallback: (ms) =>
                          _time(Duration(milliseconds: ms.round())),
                      onChanged: enabled
                          ? (ms) =>
                                preview.seek(Duration(milliseconds: ms.round()))
                          : null,
                    ),
                  ),
                  Text(_time(length)),
                ],
              );
            },
          ),
        if (preview.error case final message?)
          Text(
            message,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        FilledButton.tonalIcon(
          onPressed: enabled ? toggle : null,
          icon: Icon(
            preview.active ? Icons.pause_rounded : Icons.play_arrow_rounded,
          ),
          label: Text(
            preview.loading
                ? 'Cancel preview'
                : preview.active
                ? 'Pause preview'
                : 'Play preview',
          ),
        ),
      ],
    );
  }
}
