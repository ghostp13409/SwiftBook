import 'dart:typed_data';

class Chapter {
  const Chapter({required this.title, required this.start, this.end});

  final String title;
  final Duration start;
  final Duration? end;

  @override
  String toString() => 'Chapter($title, $start-$end)';
}

/// What SwiftBook reads from one audio file's tags.
class AudioTags {
  String? title;
  String? album;
  String? artist;
  String? albumArtist;
  String? composer;
  String? narrator;
  String? year;
  String? genre;
  String? description;
  String? series;
  String? seriesIndex;
  int? track;
  int? disc;
  Duration? duration;
  Uint8List? cover;
  String? coverMime;
  List<Chapter> chapters = [];
}
