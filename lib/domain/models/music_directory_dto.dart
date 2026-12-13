import 'package:flutter/foundation.dart' show immutable;

@immutable
class MusicDirectoryDto {
  final int id;
  final String path;

  const MusicDirectoryDto({required this.id, required this.path});

  Map<String, dynamic> toMap() {
    return {"id": id, "path": path};
  }

  factory MusicDirectoryDto.fromJson(Map<String, dynamic> json) {
    return MusicDirectoryDto(id: json["id"] as int, path: json["path"] as String);
  }
}
