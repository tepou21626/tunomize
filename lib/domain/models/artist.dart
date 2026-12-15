import 'dart:typed_data';

import 'package:tunomize/domain/models/track.dart';

class Artist {
  const Artist({
    required this.name,
    required this.songs,
    this.image,
  });

  final String name;
  final List<Track> songs;
  final Uint8List? image;
}
