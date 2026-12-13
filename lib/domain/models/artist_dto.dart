import 'package:flutter/foundation.dart' show Uint8List, immutable;

@immutable
class ArtistDto {
  final String name;
  final Uint8List? image;

  const ArtistDto({required this.name, this.image});

  Map<String, dynamic> toMap() {
    return {"name": name, "image": image};
  }

  factory ArtistDto.fromJson(Map<String, dynamic> json) {
    return ArtistDto(name: json["name"] as String);
  }
}
