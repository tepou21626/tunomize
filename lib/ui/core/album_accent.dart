import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:tunomize/domain/models/album.dart';
import 'package:tunomize/domain/models/track.dart';
import 'package:tunomize/ui/collection/view_model/collection_view_model.dart';

// Share sampling with the player without retaining evicted cover bytes.
final _samples = Expando<Future<Color?>>();

Future<Color?> coverColor(Uint8List bytes) =>
    _samples[bytes] ??= _sampleCover(bytes).catchError((Object _) => null);

Color readableAccent(Color color, Color background) {
  final luminance = background.computeLuminance();
  final target = luminance > .179 ? Colors.black : Colors.white;
  for (var step = 0; step <= 20; step++) {
    final shade = Color.lerp(color, target, step / 20)!;
    final ratio = (shade.computeLuminance() + .05) / (luminance + .05);
    if (ratio >= 4.5 || ratio <= 1 / 4.5) return shade;
  }
  return target;
}

class AlbumAccent extends StatefulWidget {
  const AlbumAccent({
    super.key,
    this.album,
    this.track,
    this.active = true,
    required this.child,
  });
  final Album? album;
  final Track? track;
  final bool active;
  final Widget child;

  @override
  State<AlbumAccent> createState() => _AlbumAccentState();
}

class _AlbumAccentState extends State<AlbumAccent> {
  Color? _color;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    if (widget.active) _load();
  }

  @override
  void didUpdateWidget(AlbumAccent old) {
    super.didUpdateWidget(old);
    final changed = old.album != widget.album || old.track != widget.track;
    if (changed) {
      _request++;
      _color = null;
    }
    if (widget.active && (changed || !old.active)) _load();
  }

  Future<void> _load() async {
    final request = ++_request;
    final library = context.read<CollectionViewModel>();
    final album = widget.album ?? library.albumByName(widget.track!.album!);
    final track = album?.songs.firstOrNull ?? widget.track;
    Color? color;
    try {
      final bytes =
          album?.image ??
          (track == null ? null : await library.loadTrackArtwork(track));
      if (bytes != null) color = await coverColor(bytes);
    } catch (_) {
      // Missing or unreadable covers use the current theme.
    }
    if (mounted && request == _request && color != _color) {
      setState(() => _color = color);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = _color == null
        ? colors.primary
        : readableAccent(_color!, colors.surface);
    return Theme(
      data: theme.copyWith(
        colorScheme: colors.copyWith(primary: accent, tertiary: accent),
      ),
      child: widget.child,
    );
  }
}

Future<Color?> _sampleCover(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(
    bytes,
    targetWidth: 40,
    targetHeight: 40,
  );
  try {
    final image = (await codec.getNextFrame()).image;
    try {
      final pixels = await image.toByteData(
        format: ui.ImageByteFormat.rawStraightRgba,
      );
      if (pixels == null) return null;
      // Group nearby hues so a photo's many shades count towards one tint.
      final groups = List.generate(13, (_) => _Swatch());
      for (int i = 0; i < pixels.lengthInBytes; i += 4) {
        final alpha = pixels.getUint8(i + 3);
        if (alpha < 128) continue;
        final r = pixels.getUint8(i);
        final g = pixels.getUint8(i + 1);
        final b = pixels.getUint8(i + 2);
        final hsv = HSVColor.fromColor(Color.fromARGB(255, r, g, b));
        final neutral = hsv.saturation < .15 || hsv.value < .12;
        final group = groups[neutral ? 12 : (hsv.hue / 30).round() % 12];
        group.add(r, g, b, neutral ? .18 : 1 + hsv.saturation);
      }
      return groups.reduce((a, b) => a.weight >= b.weight ? a : b).color;
    } finally {
      image.dispose();
    }
  } finally {
    codec.dispose();
  }
}

class _Swatch {
  double weight = 0;
  int red = 0, green = 0, blue = 0, count = 0;

  void add(int r, int g, int b, double score) {
    count++;
    weight += score;
    red += r;
    green += g;
    blue += b;
  }

  Color? get color => count == 0
      ? null
      : Color.fromARGB(255, red ~/ count, green ~/ count, blue ~/ count);
}
