import 'dart:typed_data';

import 'package:tunomize/domain/models/track.dart';

class Album {
  const Album({required this.name, required this.songs, this.image});

  final String name;
  final List<Track> songs;
  final Uint8List? image;
}
