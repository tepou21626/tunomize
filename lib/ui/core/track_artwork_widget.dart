import 'package:tunomize/ui/core/ui_metrics.dart';
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';

import 'player_hover.dart';

/// The parent row handles playback so it keeps its source queue and order.
class SongRowArtwork extends StatefulWidget {
  const SongRowArtwork({
    super.key,
    required this.track,
    required this.colorIndex,
  });
  final Track track;
  final int colorIndex;

  @override
  State<SongRowArtwork> createState() => _SongRowArtworkState();
}

class _SongRowArtworkState extends State<SongRowArtwork> {
  bool hovered = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.click,
    onEnter: (_) => setState(() => hovered = true),
    onExit: (_) => setState(() => hovered = false),
    child: CoverPop(
      hovered: hovered,
      child: TrackArtworkWidget(
        track: widget.track,
        colorIndex: widget.colorIndex,
        size: UiMetrics.artwork,
      ),
    ),
  );
}

class TrackArtworkWidget extends StatefulWidget {
  const TrackArtworkWidget({
    super.key,
    required this.track,
    required this.colorIndex,
    this.size = 48,
  });

  final Track track;
  final int colorIndex;
  final double size;

  @override
  State<TrackArtworkWidget> createState() => _TrackArtworkWidgetState();
}

class _TrackArtworkWidgetState extends State<TrackArtworkWidget> {
  // Remember failed cache entries only while their bytes are still in use.
  static final _failed = Expando<bool>();
  Future<Uint8List?>? _imageFuture;
  Future<Uint8List?>? _fallback;
  Timer? _delay;
  Timer? _idle;
  ScrollPosition? _position;
  Uint8List? _original;
  int _generation = 0;

  // Queue only one file request at a time so rows that leave the viewport
  // can drop their work before it reaches the repository.
  static final _pending = Expando<Future<void>>();

  void _scheduleOriginal() {
    _idle?.cancel();
    final generation = ++_generation;
    // The full-size saved cover takes precedence over the embedded picture.
    if (widget.track.artworkRevision > 0) return;
    if (_position?.isScrollingNotifier.value == true) return;
    _idle = Timer(const Duration(milliseconds: 250), () {
      final library = context.read<CollectionViewModel>();
      final previous = _pending[library] ?? Future<void>.value();
      _pending[library] = previous.then((_) async {
        if (!mounted || generation != _generation) return;
        final box = context.findRenderObject() as RenderBox?;
        if (box == null || !box.attached || !box.hasSize) return;
        final viewport = RenderAbstractViewport.maybeOf(box);
        if (viewport != null) {
          final bounds = MatrixUtils.transformRect(
            box.getTransformTo(viewport),
            box.paintBounds,
          );
          if (!bounds.overlaps(viewport.paintBounds)) {
            if (_original != null) setState(() => _original = null);
            return;
          }
        }
        if (_original != null) return;
        try {
          final bytes = await (_fallback ??= library.loadThumbnailFallback(
            widget.track,
          ));
          if (mounted &&
              generation == _generation &&
              bytes != null &&
              bytes.isNotEmpty &&
              _failed[bytes] != true) {
            setState(() => _original = bytes);
          }
        } catch (_) {
          // Keep the preview if the file is unavailable.
        }
      });
    });
  }

  String? _loadedPath;
  String? _loadedAlbum;
  int? _revision;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final position = Scrollable.maybeOf(context)?.position;
    if (_position != position) {
      _position?.isScrollingNotifier.removeListener(_scheduleOriginal);
      _position = position;
      _position?.isScrollingNotifier.addListener(_scheduleOriginal);
      _scheduleOriginal();
    }
    if (_loadedPath == null) _loadArtwork();
  }

  @override
  void didUpdateWidget(covariant TrackArtworkWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_revision != widget.track.artworkRevision ||
        oldWidget.track.path != widget.track.path ||
        oldWidget.track.album != widget.track.album ||
        _loadedPath != widget.track.path ||
        _loadedAlbum != widget.track.album) {
      _loadArtwork();
    }
  }

  void _loadArtwork() {
    _original = null;
    _scheduleOriginal();
    _delay?.cancel();
    _fallback = null;
    _revision = widget.track.artworkRevision;
    _loadedPath = widget.track.path;
    _loadedAlbum = widget.track.album;
    final model = context.read<CollectionViewModel>();
    final cached = model.cachedPreview(widget.track);
    if (cached != null && _failed[cached] != true) {
      _imageFuture = SynchronousFuture<Uint8List?>(cached);
    } else if (_position?.isScrollingNotifier.value == true) {
      // Only defer cache misses for rows that may leave during a fling.
      _imageFuture = null;
      _delay = Timer(const Duration(milliseconds: 100), () {
        setState(() {
          _imageFuture = model.loadTrackArtwork(widget.track);
        });
      });
    } else {
      _imageFuture = model.loadTrackArtwork(widget.track);
    }
  }

  @override
  void dispose() {
    _position?.isScrollingNotifier.removeListener(_scheduleOriginal);
    _idle?.cancel();
    _delay?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    context.select<CollectionViewModel, int>(
      (_) => widget.track.artworkRevision,
    );
    if (_revision != widget.track.artworkRevision) _loadArtwork();
    final placeholder = TrackArtworkPlaceholder(colorIndex: widget.colorIndex);
    final pixelRatio = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 3.0);
    final width = (widget.size * pixelRatio * 1.1).ceil();
    Widget thumbnail(Uint8List bytes, [Widget Function()? retry]) {
      if (bytes.isEmpty || _failed[bytes] == true) {
        return retry?.call() ?? placeholder;
      }
      return Image.memory(
        bytes,
        cacheWidth: width,
        fit: BoxFit.cover,
        frameBuilder: (_, child, frame, _) =>
            frame == null ? placeholder : child,
        errorBuilder: (_, _, _) {
          _failed[bytes] = true;
          return retry?.call() ?? placeholder;
        },
      );
    }

    Widget embedded() => FutureBuilder<Uint8List?>(
      future: _fallback ??= context
          .read<CollectionViewModel>()
          .loadThumbnailFallback(widget.track),
      builder: (_, snapshot) {
        final bytes = snapshot.data;
        return bytes == null ? placeholder : thumbnail(bytes);
      },
    );
    final preview = _imageFuture == null
        ? placeholder
        : FutureBuilder<Uint8List?>(
            future: _imageFuture,
            builder: (context, snapshot) {
              final image = snapshot.data;
              if (snapshot.connectionState != ConnectionState.done) {
                return ColoredBox(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                );
              }
              if (image != null) {
                if (image.isNotEmpty && _failed[image] != true) {
                  context.read<CollectionViewModel>().rememberPreview(
                    widget.track,
                    image,
                  );
                }
                return thumbnail(image, embedded);
              }
              // An ordinary cache miss already searches embedded covers.
              return widget.track.artworkRevision > 0 || snapshot.hasError
                  ? embedded()
                  : placeholder;
            },
          );
    final original = _original;
    return SizedBox.square(
      dimension: widget.size,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Keep the preview's decoded frame mounted throughout the upgrade.
            preview,
            if (original != null)
              Image(
                excludeFromSemantics: true,
                // Preserve native dimensions up to ~9 MiB of decoded pixels per row.
                image: ResizeImage(
                  MemoryImage(original),
                  width: 1536,
                  height: 1536,
                  policy: ResizeImagePolicy.fit,
                ),
                fit: BoxFit.cover,
                filterQuality: FilterQuality.medium,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
          ],
        ),
      ),
    );
  }
}

class TrackArtworkPlaceholder extends StatelessWidget {
  static const _coverColors = [
    [Color(0xFF7156E8), Color(0xFFB17BEA)],
    [Color(0xFF12A89E), Color(0xFF6ED3B5)],
    [Color(0xFFFF855E), Color(0xFFFFC16F)],
    [Color(0xFF4888D8), Color(0xFF73C8D2)],
  ];

  const TrackArtworkPlaceholder({super.key, required this.colorIndex});
  final int colorIndex;

  @override
  Widget build(BuildContext context) {
    final colors = _coverColors[colorIndex % _coverColors.length];
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(15),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
      ),
      child: CustomPaint(painter: _VinylPainter(colors.last)),
    );
  }
}

class _VinylPainter extends CustomPainter {
  const _VinylPainter(this.label);
  final Color label;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide * .38;
    final paint = Paint()..color = const Color(0x33000000);
    canvas.drawCircle(center + Offset(0, radius * .08), radius, paint);
    const dark = Color(0xFF181727);
    const shine = Color(0xFF48475D);
    paint.shader = const SweepGradient(
      colors: [dark, shine, dark, dark, shine, dark, dark],
    ).createShader(Offset.zero & size);
    canvas.drawCircle(center, radius, paint);
    paint
      ..shader = null
      ..style = PaintingStyle.stroke
      ..strokeWidth = radius * .025
      ..color = const Color(0x35FFFFFF);
    for (final groove in const [.55, .7, .85]) {
      canvas.drawCircle(center, radius * groove, paint);
    }
    paint.style = PaintingStyle.fill;
    canvas.drawCircle(center, radius * .38, paint..color = label);
    canvas.drawCircle(center, radius * .09, paint..color = dark);
  }

  @override
  bool shouldRepaint(_VinylPainter oldDelegate) => label != oldDelegate.label;
}
