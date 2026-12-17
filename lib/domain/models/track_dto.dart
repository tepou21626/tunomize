import 'package:flutter/foundation.dart' show immutable;

@immutable
class TrackDto {
  final int id;
  final String path;
  final int? modifiedAt;
  final int? addedAt;

  const TrackDto({
    required this.id,
    required this.path,
    this.modifiedAt,
    this.addedAt,
  });

  Map<String, dynamic> toMap() {
    return {
      "id": id,
      "path": path,
      "modifiedAt": modifiedAt,
      "addedAt": addedAt,
    };
  }

  factory TrackDto.fromJson(Map<String, dynamic> json) {
    return TrackDto(
      id: json["id"] as int,
      path: json["path"] as String,
      addedAt: json["addedAt"] as int?,
      modifiedAt: json["modifiedAt"] as int?,
    );
  }
}
