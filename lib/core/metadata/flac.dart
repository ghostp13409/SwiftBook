import 'dart:typed_data';

import 'audio_tags.dart';
import 'byte_source.dart';
import 'id3.dart';
import 'vorbis_comment.dart';

/// Reads FLAC tags (Vorbis comments, PICTURE, CHAPTERxxx) and duration.
/// Null when the file is not FLAC. Never throws on bad data.
Future<AudioTags?> readFlac(ByteSource src) async {
  try {
    return await _read(src);
  } catch (_) {
    return null;
  }
}

Future<AudioTags?> _read(ByteSource src) async {
  // Some rippers put an ID3 tag in front of the FLAC stream.
  final start = id3TagLength(await src.read(0, 10));
  final magic = await src.read(start, 4);
  if (magic.length < 4 || magic[0] != 0x66 || magic[1] != 0x4C || magic[2] != 0x61 || magic[3] != 0x43) {
    return null;
  }

  final t = AudioTags();
  var chapterStarts = <(Duration, String)>[];
  var pos = start + 4;
  for (var guard = 0; guard < 128; guard++) {
    final h = await src.read(pos, 4);
    if (h.length < 4) break;
    final last = (h[0] & 0x80) != 0;
    final type = h[0] & 0x7F;
    final len = (h[1] << 16) | (h[2] << 8) | h[3];
    pos += 4;
    if (type == 0 || type == 4 || type == 6) {
      final body = await src.read(pos, len);
      if (body.length < len) break;
      switch (type) {
        case 0:
          _streamInfo(t, body);
        case 4:
          chapterStarts = applyVorbisComments(t, body);
        case 6:
          applyFlacPicture(t, body);
      }
    }
    pos += len;
    if (last) break;
  }
  if (chapterStarts.isNotEmpty) t.chapters = finishChapters(chapterStarts, t.duration);
  return t;
}

void _streamInfo(AudioTags t, Uint8List b) {
  if (b.length < 18) return;
  final rate = (b[10] << 12) | (b[11] << 4) | (b[12] >> 4);
  final samples = ((b[13] & 0x0F) * 0x100000000) + ((b[14] << 24) | (b[15] << 16) | (b[16] << 8) | b[17]);
  if (rate > 0 && samples > 0) t.duration = Duration(microseconds: samples * 1000000 ~/ rate);
}
