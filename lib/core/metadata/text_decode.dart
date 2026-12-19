import 'dart:convert';
import 'dart:typed_data';

import 'audio_tags.dart';

/// ID3 text encodings: 0 Latin-1, 1 UTF-16 with BOM, 2 UTF-16BE, 3 UTF-8.
String decodeText(Uint8List b, int enc) {
  switch (enc) {
    case 1:
      return _utf16(b, bomDefaultLittle: true);
    case 2:
      return _utf16(b, bomDefaultLittle: false);
    case 3:
      return utf8.decode(b, allowMalformed: true);
    default:
      return latin1.decode(b);
  }
}

String _utf16(Uint8List b, {required bool bomDefaultLittle}) {
  final units = <int>[];
  var little = bomDefaultLittle;
  var i = 0;
  while (i + 1 < b.length) {
    final unit = little ? b[i] | (b[i + 1] << 8) : (b[i] << 8) | b[i + 1];
    i += 2;
    if (unit == 0xFEFF) continue; // BOM in our byte order
    if (unit == 0xFFFE) {
      little = !little; // BOM in the other order: swap and skip it
      continue;
    }
    units.add(unit);
  }
  return String.fromCharCodes(units);
}

/// Index of the string terminator starting at [from] (end of data if none).
int findTerminator(Uint8List d, int from, int enc) {
  if (enc == 1 || enc == 2) {
    for (var i = from; i + 1 < d.length; i += 2) {
      if (d[i] == 0 && d[i + 1] == 0) return i;
    }
    return d.length;
  }
  final i = d.indexOf(0, from);
  return i < 0 ? d.length : i;
}

/// Position just after a terminator found by [findTerminator].
int skipTerminator(int at, int enc, int length) {
  final n = (enc == 1 || enc == 2) ? 2 : 1;
  return (at + n).clamp(0, length);
}

int u32(List<int> b, int p) => (b[p] << 24) | (b[p + 1] << 16) | (b[p + 2] << 8) | b[p + 3];

int syncsafe32(List<int> b, int p) =>
    ((b[p] & 0x7F) << 21) | ((b[p + 1] & 0x7F) << 14) | ((b[p + 2] & 0x7F) << 7) | (b[p + 3] & 0x7F);

int? leadingInt(String? s) {
  if (s == null) return null;
  final m = RegExp(r'^\s*(\d+)').firstMatch(s);
  return m == null ? null : int.parse(m.group(1)!);
}

/// Free-form fields (ID3 TXXX, MP4 "----", Vorbis comments) that audiobook
/// taggers use for narrator, series and description. [key] is upper case.
void applyCustomField(AudioTags t, String key, String value) {
  switch (key) {
    case 'NARRATOR' || 'NARRATEDBY' || 'NARRATED BY' || 'READER' || 'PERFORMER':
      t.narrator ??= value;
    case 'SERIES' || 'MVNM' || 'SERIES NAME' || 'MOVEMENTNAME':
      t.series ??= value;
    case 'SERIES-PART' || 'SERIES PART' || 'SERIESPART' || 'MVIN' || 'PART' || 'MOVEMENT':
      t.seriesIndex ??= value;
    case 'DESCRIPTION' || 'SUMMARY' || 'DESC' || 'COMMENT':
      t.description ??= value;
  }
}
