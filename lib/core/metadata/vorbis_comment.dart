import 'dart:convert';
import 'dart:typed_data';

import 'audio_tags.dart';
import 'text_decode.dart';

/// Applies a Vorbis comment block (FLAC VORBIS_COMMENT, Ogg comment packet
/// after its magic) to [t]. Chapters (CHAPTERxxx) are returned as start/title
/// pairs for the caller to finish once it knows the duration.
List<(Duration, String)> applyVorbisComments(AudioTags t, Uint8List d) {
  var p = 0;
  int le32() {
    final v = d[p] | (d[p + 1] << 8) | (d[p + 2] << 16) | (d[p + 3] << 24);
    p += 4;
    return v;
  }

  if (d.length < 8) return [];
  final vendorLen = le32();
  p += vendorLen;
  if (p + 4 > d.length) return [];
  final count = le32();
  final chapterStarts = <String, Duration>{};
  final chapterNames = <String, String>{};

  for (var i = 0; i < count && p + 4 <= d.length; i++) {
    final len = le32();
    if (len < 0 || p + len > d.length) break;
    final entry = utf8.decode(d.sublist(p, p + len), allowMalformed: true);
    p += len;
    final eq = entry.indexOf('=');
    if (eq <= 0) continue;
    final key = entry.substring(0, eq).toUpperCase();
    final value = entry.substring(eq + 1).trim();
    if (value.isEmpty) continue;

    final ch = RegExp(r'^CHAPTER(\d+)(NAME)?$').firstMatch(key);
    if (ch != null) {
      if (ch.group(2) != null) {
        chapterNames[ch.group(1)!] = value;
      } else {
        final start = _parseTimestamp(value);
        if (start != null) chapterStarts[ch.group(1)!] = start;
      }
      continue;
    }

    switch (key) {
      case 'TITLE':
        t.title ??= value;
      case 'ALBUM':
        t.album ??= value;
      case 'ARTIST':
        t.artist = t.artist == null ? value : '${t.artist}, $value';
      case 'ALBUMARTIST' || 'ALBUM ARTIST':
        t.albumArtist ??= value;
      case 'COMPOSER':
        t.composer ??= value;
      case 'DATE' || 'YEAR':
        t.year ??= RegExp(r'\d{4}').firstMatch(value)?.group(0) ?? value;
      case 'GENRE':
        t.genre ??= value;
      case 'TRACKNUMBER':
        t.track ??= leadingInt(value);
      case 'DISCNUMBER':
        t.disc ??= leadingInt(value);
      case 'METADATA_BLOCK_PICTURE':
        if (t.cover == null) {
          try {
            applyFlacPicture(t, base64.decode(value));
          } catch (_) {}
        }
      default:
        applyCustomField(t, key, value);
    }
  }

  final keys = chapterStarts.keys.toList()..sort();
  return [
    for (final k in keys) (chapterStarts[k]!, chapterNames[k] ?? ''),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
}

/// A FLAC PICTURE block (also used base64-encoded in Ogg comments).
void applyFlacPicture(AudioTags t, Uint8List d) {
  var p = 0;
  int be32() {
    final v = u32(d, p);
    p += 4;
    return v;
  }

  final type = be32();
  final mimeLen = be32();
  final mime = ascii.decode(d.sublist(p, p + mimeLen), allowInvalid: true);
  p += mimeLen;
  final descLen = be32();
  p += descLen + 16;
  final dataLen = be32();
  if (p + dataLen > d.length) return;
  if (t.cover == null || type == 3) {
    t.cover = Uint8List.fromList(d.sublist(p, p + dataLen));
    t.coverMime = mime.isEmpty ? 'image/jpeg' : mime.toLowerCase();
  }
}

/// Turns chapter starts into chapters with end times.
List<Chapter> finishChapters(List<(Duration, String)> starts, Duration? total) => [
      for (var i = 0; i < starts.length; i++)
        Chapter(
          title: starts[i].$2.isEmpty ? 'Chapter ${i + 1}' : starts[i].$2,
          start: starts[i].$1,
          end: i + 1 < starts.length ? starts[i + 1].$1 : total,
        ),
    ];

Duration? _parseTimestamp(String s) {
  final m = RegExp(r'^(\d+):(\d{1,2}):(\d{1,2})(?:[.,](\d+))?$').firstMatch(s);
  if (m == null) return null;
  final frac = m.group(4) ?? '0';
  final ms = int.parse(frac.padRight(3, '0').substring(0, 3));
  return Duration(
    hours: int.parse(m.group(1)!),
    minutes: int.parse(m.group(2)!),
    seconds: int.parse(m.group(3)!),
    milliseconds: ms,
  );
}
