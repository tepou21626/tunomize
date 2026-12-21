import 'dart:async';
import 'dart:typed_data';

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
        size: 68,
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
  String? _loadedPath;
  String? _loadedAlbum;
  int? _revision;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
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
    _delay?.cancel();
    _fallback = null;
    _revision = widget.track.artworkRevision;
    _loadedPath = widget.track.path;
    _loadedAlbum = widget.track.album;
    final model = context.read<CollectionViewModel>();
    // Skip file reads for rows that leave the list during a fast scroll.
    if (Scrollable.maybeOf(context)?.position.isScrollingNotifier.value ==
        true) {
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
    final width = (widget.size * MediaQuery.devicePixelRatioOf(context))
        .ceil()
        .clamp(1, (widget.size * 3).ceil());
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
    return SizedBox.square(
      dimension: widget.size,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: _imageFuture == null
            ? placeholder
            : FutureBuilder<Uint8List?>(
                future: _imageFuture,
                builder: (context, snapshot) {
                  final image = snapshot.data;
                  if (snapshot.connectionState != ConnectionState.done) {
                    return placeholder;
                  }
                  if (image != null) return thumbnail(image, embedded);
                  // An ordinary cache miss already searches embedded covers.
                  return widget.track.artworkRevision > 0 || snapshot.hasError
                      ? embedded()
                      : placeholder;
                },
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
