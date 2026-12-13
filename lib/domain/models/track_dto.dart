import 'package:flutter/foundation.dart' show immutable;

@immutable
class TrackDto {
  final int id;
  final String path;
  final int? modifiedAt;

  const TrackDto({required this.id, required this.path, this.modifiedAt});

  Map<String, dynamic> toMap() {
    return {"id": id, "path": path, "modifiedAt": modifiedAt};
  }

  factory TrackDto.fromJson(Map<String, dynamic> json) {
    return TrackDto(
      id: json["id"] as int,
      path: json["path"] as String,
      modifiedAt: json["modifiedAt"] as int?,
    );
  }
}
