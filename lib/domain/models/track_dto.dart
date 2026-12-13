import 'package:flutter/foundation.dart' show immutable;

@immutable
class TrackDto {
  final int id;
  final String path;

  const TrackDto({required this.id, required this.path});

  Map<String, dynamic> toMap() {
    return {"id": id, "path": path};
  }

  factory TrackDto.fromJson(Map<String, dynamic> json) {
    return TrackDto(id: json["id"] as int, path: json["path"] as String);
  }
}
