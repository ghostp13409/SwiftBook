import 'dart:convert';
import 'dart:typed_data';

import 'audio_tags.dart';
import 'byte_source.dart';
import 'text_decode.dart';

const _topLevel = {'ftyp', 'moov', 'mdat', 'free', 'skip', 'wide', 'pdin', 'uuid', 'moof', 'mfra', 'meta'};
const _maxMoov = 64 * 1024 * 1024;

/// Reads MP4 / M4A / M4B tags, duration and chapters. Null when not MP4.
///
/// Chapters come from the QuickTime chapter track (Audible, iTunes) when
/// there is one, otherwise from a Nero `chpl` box. Never throws on bad data.
Future<AudioTags?> readMp4(ByteSource src) async {
  try {
    return await _read(src);
  } catch (_) {
    return null;
  }
}

Future<AudioTags?> _read(ByteSource src) async {
  final first = await _boxHeaderAt(src, 0);
  if (first == null || !_topLevel.contains(first.type)) return null;

  _Box? moov;
  var pos = 0;
  while (pos < src.length) {
    final h = await _boxHeaderAt(src, pos);
    if (h == null) break;
    if (h.type == 'moov') {
      moov = h;
      break;
    }
    if (h.size <= 0) break;
    pos += h.size;
  }
  if (moov == null) return AudioTags();

  final moovLen = (moov.size - moov.headerLen).clamp(0, _maxMoov);
  final data = await src.read(moov.offset + moov.headerLen, moovLen);
  final tags = AudioTags();
  final tracks = <_Track>[];
  List<(int, String)>? nero; // (start in 100 ns, title)
  int? timescale;
  int? duration;

  for (final b in _children(data, 0, data.length)) {
    switch (b.type) {
      case 'mvhd':
        final v = data[b.body];
        if (v == 1) {
          timescale = u32(data, b.body + 20);
          duration = _u64(data, b.body + 24);
        } else {
          timescale = u32(data, b.body + 12);
          duration = u32(data, b.body + 16);
        }
      case 'trak':
        tracks.add(_parseTrak(data, b));
      case 'udta':
        for (final u in _children(data, b.body, b.end)) {
          if (u.type == 'meta') _parseMeta(data, u, tags);
          if (u.type == 'chpl') nero = _parseChpl(data, u);
        }
      case 'meta':
        _parseMeta(data, b, tags);
    }
  }

  if (timescale != null && timescale > 0 && duration != null && duration > 0) {
    tags.duration = Duration(microseconds: (duration * 1000000) ~/ timescale);
  }

  var chapters = await _chapterTrack(src, tracks);
  if ((chapters == null || chapters.isEmpty) && nero != null) {
    chapters = [
      for (final (start, title) in nero!) (Duration(microseconds: start ~/ 10), title),
    ];
  }
  if (chapters != null && chapters.isNotEmpty) {
    tags.chapters = [
      for (var i = 0; i < chapters.length; i++)
        Chapter(
          title: chapters[i].$2.isEmpty ? 'Chapter ${i + 1}' : chapters[i].$2,
          start: chapters[i].$1,
          end: i + 1 < chapters.length ? chapters[i + 1].$1 : tags.duration,
        ),
    ];
  }
  return tags;
}

class _Box {
  _Box(this.type, this.offset, this.size, this.headerLen);
  final String type;
  final int offset;
  final int size;
  final int headerLen;
  int get body => offset + headerLen;
  int get end => offset + size;
}

Future<_Box?> _boxHeaderAt(ByteSource src, int pos) async {
  final h = await src.read(pos, 16);
  if (h.length < 8) return null;
  var size = u32(h, 0);
  final type = latin1.decode(h.sublist(4, 8));
  var headerLen = 8;
  if (size == 1) {
    if (h.length < 16) return null;
    size = _u64(h, 8);
    headerLen = 16;
  } else if (size == 0) {
    size = src.length - pos;
  }
  if (size < headerLen) return null;
  return _Box(type, pos, size, headerLen);
}

/// Child boxes inside [start, end) of an in-memory buffer.
Iterable<_Box> _children(Uint8List d, int start, int end) sync* {
  var pos = start;
  final limit = end.clamp(0, d.length);
  while (pos + 8 <= limit) {
    var size = u32(d, pos);
    final type = latin1.decode(d.sublist(pos + 4, pos + 8));
    var headerLen = 8;
    if (size == 1) {
      if (pos + 16 > limit) return;
      size = _u64(d, pos + 8);
      headerLen = 16;
    } else if (size == 0) {
      size = limit - pos;
    }
    if (size < headerLen || pos + size > limit) return;
    yield _Box(type, pos, size, headerLen);
    pos += size;
  }
}

class _Track {
  int id = 0;
  String handler = '';
  int timescale = 0;
  List<int> chapterRefs = [];
  List<(int count, int delta)> stts = [];
  List<int> sizes = [];
  List<(int firstChunk, int perChunk)> stsc = [];
  List<int> chunkOffsets = [];
}

_Track _parseTrak(Uint8List d, _Box trak) {
  final t = _Track();
  for (final b in _children(d, trak.body, trak.end)) {
    switch (b.type) {
      case 'tkhd':
        t.id = d[b.body] == 1 ? u32(d, b.body + 20) : u32(d, b.body + 12);
      case 'tref':
        for (final r in _children(d, b.body, b.end)) {
          if (r.type == 'chap') {
            for (var p = r.body; p + 4 <= r.end; p += 4) {
              t.chapterRefs.add(u32(d, p));
            }
          }
        }
      case 'mdia':
        _parseMdia(d, b, t);
    }
  }
  return t;
}

void _parseMdia(Uint8List d, _Box mdia, _Track t) {
  for (final b in _children(d, mdia.body, mdia.end)) {
    switch (b.type) {
      case 'mdhd':
        t.timescale = d[b.body] == 1 ? u32(d, b.body + 20) : u32(d, b.body + 12);
      case 'hdlr':
        t.handler = latin1.decode(d.sublist(b.body + 8, b.body + 12));
      case 'minf':
        for (final m in _children(d, b.body, b.end)) {
          if (m.type == 'stbl') _parseStbl(d, m, t);
        }
    }
  }
}

void _parseStbl(Uint8List d, _Box stbl, _Track t) {
  for (final b in _children(d, stbl.body, stbl.end)) {
    final p = b.body + 4; // skip version + flags
    switch (b.type) {
      case 'stts':
        final n = u32(d, p);
        for (var i = 0; i < n && p + 4 + i * 8 + 8 <= b.end; i++) {
          t.stts.add((u32(d, p + 4 + i * 8), u32(d, p + 8 + i * 8)));
        }
      case 'stsz':
        final uniform = u32(d, p);
        final n = u32(d, p + 4);
        for (var i = 0; i < n; i++) {
          if (uniform != 0) {
            t.sizes.add(uniform);
          } else if (p + 8 + i * 4 + 4 <= b.end) {
            t.sizes.add(u32(d, p + 8 + i * 4));
          }
        }
      case 'stsc':
        final n = u32(d, p);
        for (var i = 0; i < n && p + 4 + i * 12 + 12 <= b.end; i++) {
          t.stsc.add((u32(d, p + 4 + i * 12), u32(d, p + 8 + i * 12)));
        }
      case 'stco':
        final n = u32(d, p);
        for (var i = 0; i < n && p + 4 + i * 4 + 4 <= b.end; i++) {
          t.chunkOffsets.add(u32(d, p + 4 + i * 4));
        }
      case 'co64':
        final n = u32(d, p);
        for (var i = 0; i < n && p + 4 + i * 8 + 8 <= b.end; i++) {
          t.chunkOffsets.add(_u64(d, p + 4 + i * 8));
        }
    }
  }
}

/// Chapters from the text track that an audio track points to via tref/chap.
Future<List<(Duration, String)>?> _chapterTrack(ByteSource src, List<_Track> tracks) async {
  final refs = {for (final t in tracks) ...t.chapterRefs};
  if (refs.isEmpty) return null;
  final text = tracks.where((t) => refs.contains(t.id)).firstOrNull;
  if (text == null || text.timescale <= 0 || text.sizes.isEmpty) return null;

  final offsets = _sampleOffsets(text);
  final out = <(Duration, String)>[];
  var time = 0;
  var sample = 0;
  for (final (count, delta) in text.stts) {
    for (var i = 0; i < count; i++) {
      if (sample >= offsets.length || sample >= text.sizes.length) break;
      final raw = await src.read(offsets[sample], text.sizes[sample]);
      out.add((Duration(microseconds: (time * 1000000) ~/ text.timescale), _sampleText(raw)));
      time += delta;
      sample++;
    }
  }
  return out;
}

List<int> _sampleOffsets(_Track t) {
  final out = <int>[];
  if (t.chunkOffsets.isEmpty) return out;
  final runs = t.stsc.isEmpty ? [(1, 1)] : t.stsc;
  var sample = 0;
  for (var chunk = 1; chunk <= t.chunkOffsets.length; chunk++) {
    var perChunk = 1;
    for (final (first, n) in runs) {
      if (first <= chunk) perChunk = n;
    }
    var off = t.chunkOffsets[chunk - 1];
    for (var i = 0; i < perChunk && sample < t.sizes.length; i++) {
      out.add(off);
      off += t.sizes[sample];
      sample++;
    }
  }
  return out;
}

String _sampleText(Uint8List raw) {
  if (raw.length < 2) return '';
  final len = (raw[0] << 8) | raw[1];
  final end = (2 + len).clamp(2, raw.length);
  final body = Uint8List.sublistView(raw, 2, end);
  if (body.length >= 2 && body[0] == 0xFE && body[1] == 0xFF) {
    return decodeText(Uint8List.sublistView(body, 2), 2).trim();
  }
  return utf8.decode(body, allowMalformed: true).trim();
}

List<(int, String)> _parseChpl(Uint8List d, _Box b) {
  final version = d[b.body];
  var p = b.body + 4;
  if (version == 1) p += 4;
  if (p >= b.end) return [];
  final count = d[p];
  p += 1;
  final out = <(int, String)>[];
  for (var i = 0; i < count && p + 9 <= b.end; i++) {
    final start = _u64(d, p);
    final len = d[p + 8];
    p += 9;
    if (p + len > b.end) break;
    out.add((start, utf8.decode(d.sublist(p, p + len), allowMalformed: true).trim()));
    p += len;
  }
  return out;
}

void _parseMeta(Uint8List d, _Box meta, AudioTags t) {
  // iTunes meta is a full box (4 bytes version/flags); QuickTime meta is not.
  var start = meta.body;
  if (start + 8 <= meta.end && latin1.decode(d.sublist(start + 4, start + 8)) != 'hdlr') start += 4;
  for (final b in _children(d, start, meta.end)) {
    if (b.type == 'ilst') _parseIlst(d, b, t);
  }
}

void _parseIlst(Uint8List d, _Box ilst, AudioTags t) {
  String? desc, longDesc, comment;
  for (final item in _children(d, ilst.body, ilst.end)) {
    if (item.type == '----') {
      _freeform(d, item, t);
      continue;
    }
    final data = _children(d, item.body, item.end).where((b) => b.type == 'data').firstOrNull;
    if (data == null || data.size < 16) continue;
    final kind = u32(d, data.body) & 0xFFFFFF;
    final value = Uint8List.sublistView(d, data.body + 8, data.end);
    String text() => utf8.decode(value, allowMalformed: true).trim();
    switch (item.type) {
      case '©nam':
        t.title = text();
      case '©alb':
        t.album = text();
      case '©ART':
        t.artist = text();
      case 'aART':
        t.albumArtist = text();
      case '©wrt':
        t.composer = text();
      case '©nrt':
        t.narrator ??= text();
      case '©day':
        final y = RegExp(r'\d{4}').firstMatch(text());
        t.year = y?.group(0) ?? text();
      case '©gen':
        t.genre = text();
      case 'desc':
        desc = text();
      case 'ldes':
        longDesc = text();
      case '©cmt':
        comment = text();
      case 'trkn':
        if (value.length >= 4) t.track = (value[2] << 8) | value[3];
      case 'disk':
        if (value.length >= 4) t.disc = (value[2] << 8) | value[3];
      case 'covr':
        if (t.cover == null && value.isNotEmpty) {
          t.cover = Uint8List.fromList(value);
          t.coverMime = kind == 14 ? 'image/png' : 'image/jpeg';
        }
    }
  }
  for (final s in [longDesc, desc, comment]) {
    if (s != null && s.isNotEmpty) {
      t.description ??= s;
      break;
    }
  }
}

void _freeform(Uint8List d, _Box item, AudioTags t) {
  String? name;
  String? value;
  for (final b in _children(d, item.body, item.end)) {
    if (b.type == 'name' && b.body + 4 <= b.end) {
      name = utf8.decode(d.sublist(b.body + 4, b.end), allowMalformed: true).trim();
    } else if (b.type == 'data' && b.body + 8 <= b.end) {
      value = utf8.decode(d.sublist(b.body + 8, b.end), allowMalformed: true).trim();
    }
  }
  if (name != null && value != null && value.isNotEmpty) {
    applyCustomField(t, name.toUpperCase(), value);
  }
}

int _u64(List<int> b, int p) => u32(b, p) * 0x100000000 + u32(b, p + 4);
