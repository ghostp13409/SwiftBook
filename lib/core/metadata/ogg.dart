import 'dart:convert';
import 'dart:typed_data';

import 'audio_tags.dart';
import 'byte_source.dart';
import 'vorbis_comment.dart';

/// Reads Ogg Vorbis / Opus tags, cover and duration. Null when not Ogg.
/// Never throws on bad data.
Future<AudioTags?> readOgg(ByteSource src) async {
  try {
    return await _read(src);
  } catch (_) {
    return null;
  }
}

const _maxHeaderBytes = 16 * 1024 * 1024;

Future<AudioTags?> _read(ByteSource src) async {
  final magic = await src.read(0, 4);
  if (magic.length < 4 || ascii.decode(magic, allowInvalid: true) != 'OggS') return null;

  // Collect the first two packets (identification + comments).
  final packets = <List<int>>[];
  var current = <int>[];
  var pos = 0;
  var total = 0;
  while (packets.length < 2 && pos < src.length && total < _maxHeaderBytes) {
    final h = await src.read(pos, 27);
    if (h.length < 27 || h[0] != 0x4F || h[1] != 0x67 || h[2] != 0x67 || h[3] != 0x53) break;
    final nSeg = h[26];
    final table = await src.read(pos + 27, nSeg);
    final bodyLen = table.fold<int>(0, (a, b) => a + b);
    final body = await src.read(pos + 27 + nSeg, bodyLen);
    var off = 0;
    for (final seg in table) {
      current.addAll(body.sublist(off, (off + seg).clamp(0, body.length)));
      off += seg;
      if (seg < 255) {
        packets.add(current);
        current = <int>[];
        if (packets.length == 2) break;
      }
    }
    total += bodyLen;
    pos += 27 + nSeg + bodyLen;
  }
  if (packets.isEmpty) return null;

  final t = AudioTags();
  final id = Uint8List.fromList(packets[0]);
  int? rate;
  var preSkip = 0;
  var isOpus = false;
  if (_startsWith(id, 'OpusHead')) {
    isOpus = true;
    rate = 48000;
    if (id.length >= 12) preSkip = id[10] | (id[11] << 8);
  } else if (id.length >= 16 && id[0] == 1 && _startsWith(id.sublist(1), 'vorbis')) {
    rate = id[12] | (id[13] << 8) | (id[14] << 16) | (id[15] << 24);
  }

  var chapterStarts = <(Duration, String)>[];
  if (packets.length > 1) {
    final c = Uint8List.fromList(packets[1]);
    if (isOpus && _startsWith(c, 'OpusTags')) {
      chapterStarts = applyVorbisComments(t, Uint8List.sublistView(c, 8));
    } else if (c.isNotEmpty && c[0] == 3 && _startsWith(c.sublist(1), 'vorbis')) {
      chapterStarts = applyVorbisComments(t, Uint8List.sublistView(c, 7));
    }
  }

  final granule = await _lastGranule(src);
  if (rate != null && rate > 0 && granule != null) {
    final samples = granule - preSkip;
    if (samples > 0) t.duration = Duration(microseconds: samples * 1000000 ~/ rate);
  }
  if (chapterStarts.isNotEmpty) t.chapters = finishChapters(chapterStarts, t.duration);
  return t;
}

/// Granule position of the last Ogg page (scans back from the end).
Future<int?> _lastGranule(ByteSource src) async {
  const window = 65536;
  final from = (src.length - window).clamp(0, src.length);
  final tail = await src.read(from, src.length - from);
  for (var i = tail.length - 27; i >= 0; i--) {
    if (tail[i] == 0x4F && tail[i + 1] == 0x67 && tail[i + 2] == 0x67 && tail[i + 3] == 0x53 && tail[i + 4] == 0) {
      var g = 0;
      for (var k = 7; k >= 0; k--) {
        g = g * 256 + tail[i + 6 + k];
      }
      if (g >= 0 && tail.sublist(i + 6, i + 14).any((b) => b != 0xFF)) return g;
    }
  }
  return null;
}

bool _startsWith(List<int> b, String s) {
  if (b.length < s.length) return false;
  for (var i = 0; i < s.length; i++) {
    if (b[i] != s.codeUnitAt(i)) return false;
  }
  return true;
}
