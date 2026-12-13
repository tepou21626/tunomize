import 'package:flutter/foundation.dart' show immutable;

@immutable
class TrackMetadataDto {
  final int trackId;
  final String title;
  final String artistName;
  final String? albumName;
  final int? year;

  const TrackMetadataDto({
    required this.trackId,
    required this.title,
    required this.artistName,
    this.albumName,
    this.year,
  });

  Map<String, dynamic> toMap() {
    return {
      "trackId": trackId,
      "title": title,
      "artistName": artistName,
      "albumName": albumName,
      "year": year,
    };
  }

  factory TrackMetadataDto.fromJson(Map<String, dynamic> json) {
    return TrackMetadataDto(
      trackId: json["trackId"] as int,
      title: json["title"] as String,
      artistName: json["artistName"] as String,
      albumName: json["albumName"] as String?,
      year: json["year"] as int?,
    );
  }
}
