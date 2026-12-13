import 'package:flutter/foundation.dart' show Uint8List, immutable;

@immutable
class AlbumDto {
  final String name;
  final Uint8List? image;

  const AlbumDto({required this.name, this.image});

  Map<String, dynamic> toMap() {
    return {"name": name, "image": image};
  }

  factory AlbumDto.fromJson(Map<String, dynamic> json) {
    return AlbumDto(name: json["name"] as String);
  }
}
