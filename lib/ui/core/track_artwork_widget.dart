import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';

class TrackArtworkWidget extends StatefulWidget {
  const TrackArtworkWidget({
    super.key,
    required this.track,
    required this.colorIndex,
  });

  final Track track;
  final int colorIndex;

  @override
  State<TrackArtworkWidget> createState() => _TrackArtworkWidgetState();
}

class _TrackArtworkWidgetState extends State<TrackArtworkWidget> {
  static const _coverColors = [
    [Color(0xFF7156E8), Color(0xFFB17BEA)],
    [Color(0xFF12A89E), Color(0xFF6ED3B5)],
    [Color(0xFFFF855E), Color(0xFFFFC16F)],
    [Color(0xFF4888D8), Color(0xFF73C8D2)],
  ];

  Future<Uint8List?>? _imageFuture;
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
    final colors = _coverColors[widget.colorIndex % _coverColors.length];
    return SizedBox.square(
      dimension: 48,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: _imageFuture == null
            ? _placeholder(colors)
            : FutureBuilder<Uint8List?>(
                future: _imageFuture,
                builder: (context, snapshot) {
                  final image = snapshot.data;
                  if (image == null || image.isEmpty) {
                    return _placeholder(colors);
                  }
                  return Image.memory(
                    image,
                    cacheWidth: (48 * MediaQuery.devicePixelRatioOf(context))
                        .ceil()
                        .clamp(1, 144),
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => _placeholder(colors),
                  );
                },
              ),
      ),
    );
  }

  Widget _placeholder(List<Color> colors) => DecoratedBox(
    decoration: BoxDecoration(gradient: LinearGradient(colors: colors)),
    child: const Icon(Icons.music_note_rounded, color: Colors.white),
  );
}
