import 'dart:convert';
import 'dart:typed_data';

import 'audio_tags.dart';
import 'byte_source.dart';
import 'text_decode.dart';

/// Reads an ID3v2.2/2.3/2.4 tag at the start of [src]. Null when there is none.
///
/// Never throws on bad data: a broken frame ends the read and whatever was
/// read before it is kept.
Future<AudioTags?> readId3(ByteSource src) async {
  final header = await src.read(0, 10);
  if (header.length < 10 || header[0] != 0x49 || header[1] != 0x44 || header[2] != 0x33) {
    return null;
  }
  final version = header[3];
  if (version < 2 || version > 4) return null;
  final flags = header[5];
  final size = syncsafe32(header, 6);
  var body = await src.read(10, size);
  if (version < 4 && (flags & 0x80) != 0) body = _deUnsync(body);

  var pos = 0;
  if (version >= 3 && (flags & 0x40) != 0 && body.length >= 4) {
    // Extended header: v2.3 size excludes its own 4 bytes, v2.4 is syncsafe and includes them.
    pos = version == 3 ? u32(body, 0) + 4 : syncsafe32(body, 0);
    if (pos > body.length) pos = body.length;
  }

  final ctx = _Ctx(AudioTags(), version);
  for (final frame in _FrameReader(version).frames(body, pos)) {
    try {
      ctx.apply(frame);
    } catch (_) {
      // Skip a frame we cannot make sense of.
    }
  }
  ctx.tags.chapters = ctx.orderedChapters();
  return ctx.tags;
}

/// Size of the ID3v2 tag at the start of a file (header included), or 0.
int id3TagLength(List<int> head) {
  if (head.length < 10 || head[0] != 0x49 || head[1] != 0x44 || head[2] != 0x33) return 0;
  final footer = (head[5] & 0x10) != 0 ? 10 : 0;
  return 10 + syncsafe32(head, 6) + footer;
}

class _Frame {
  _Frame(this.id, this.data);
  final String id;
  final Uint8List data;
}

class _FrameReader {
  _FrameReader(this.version);
  final int version;

  int get _headerLen => version == 2 ? 6 : 10;
  int get _idLen => version == 2 ? 3 : 4;

  Iterable<_Frame> frames(Uint8List body, int start) sync* {
    var pos = start;
    while (pos + _headerLen <= body.length) {
      final id = _readId(body, pos);
      if (id == null) break; // padding or garbage
      final size = _frameSize(body, pos);
      final dataStart = pos + _headerLen;
      if (size < 0 || dataStart + size > body.length) break;
      final raw = Uint8List.sublistView(body, dataStart, dataStart + size);
      pos = dataStart + size;
      final data = version >= 3 ? _handleFormatFlags(raw, body[dataStart - 1]) : raw;
      if (data != null) yield _Frame(id, data);
    }
  }

  String? _readId(Uint8List b, int pos) {
    for (var i = 0; i < _idLen; i++) {
      final c = b[pos + i];
      final ok = (c >= 0x41 && c <= 0x5A) || (c >= 0x30 && c <= 0x39);
      if (!ok) return null;
    }
    return ascii.decode(b.sublist(pos, pos + _idLen));
  }

  int _frameSize(Uint8List b, int pos) {
    if (version == 2) return (b[pos + 3] << 16) | (b[pos + 4] << 8) | b[pos + 5];
    if (version == 3) return u32(b, pos + 4);
    // v2.4 sizes are syncsafe, but some taggers write plain integers.
    final safe = syncsafe32(b, pos + 4);
    final plain = u32(b, pos + 4);
    if (safe == plain) return safe;
    if (_looksLikeNextFrame(b, pos + 10 + safe)) return safe;
    if (_looksLikeNextFrame(b, pos + 10 + plain)) return plain;
    return safe;
  }

  bool _looksLikeNextFrame(Uint8List b, int pos) {
    if (pos == b.length) return true;
    if (pos + 4 > b.length) return false;
    if (b[pos] == 0) return true; // padding
    return _readId(b, pos) != null;
  }

  /// Returns null when the frame is compressed or encrypted (we skip those).
  Uint8List? _handleFormatFlags(Uint8List data, int fmt) {
    var d = data;
    if (version == 3) {
      if ((fmt & 0x80) != 0 || (fmt & 0x40) != 0) return null;
      if ((fmt & 0x20) != 0 && d.isNotEmpty) d = Uint8List.sublistView(d, 1);
      return d;
    }
    if ((fmt & 0x08) != 0 || (fmt & 0x04) != 0) return null;
    if ((fmt & 0x40) != 0 && d.isNotEmpty) d = Uint8List.sublistView(d, 1);
    if ((fmt & 0x01) != 0 && d.length >= 4) d = Uint8List.sublistView(d, 4);
    if ((fmt & 0x02) != 0) d = _deUnsync(d);
    return d;
  }
}

const _v22 = {
  'TT2': 'TIT2',
  'TAL': 'TALB',
  'TP1': 'TPE1',
  'TP2': 'TPE2',
  'TCM': 'TCOM',
  'TYE': 'TYER',
  'TRK': 'TRCK',
  'TPA': 'TPOS',
  'COM': 'COMM',
  'TXX': 'TXXX',
  'TCO': 'TCON',
  'PIC': 'APIC',
  'TLE': 'TLEN',
};

/// State for reading one tag.
class _Ctx {
  _Ctx(this.tags, this.version);

  final AudioTags tags;
  final int version;
  final Map<String, Chapter> _chapters = {};
  List<String>? _topToc;
  List<String>? _firstToc;
  bool _coverIsFront = false;

  void apply(_Frame f) {
    final t = tags;
    final id = version == 2 ? (_v22[f.id] ?? f.id) : f.id;
    final d = f.data;
    switch (id) {
      case 'TIT2':
        t.title = _text(d);
      case 'TALB':
        t.album = _text(d);
      case 'TPE1':
        t.artist = _text(d, joinAll: true);
      case 'TPE2':
        t.albumArtist = _text(d, joinAll: true);
      case 'TCOM':
        t.composer = _text(d, joinAll: true);
      case 'TDRC' || 'TYER' || 'TDOR':
        t.year ??= _text(d)?.split('-').first;
      case 'TCON':
        t.genre = _genre(_text(d));
      case 'TRCK':
        t.track = leadingInt(_text(d));
      case 'TPOS':
        t.disc = leadingInt(_text(d));
      case 'TLEN':
        final ms = int.tryParse(_text(d) ?? '');
        if (ms != null && ms > 0) t.duration = Duration(milliseconds: ms);
      case 'MVNM':
        t.series ??= _text(d);
      case 'MVIN':
        t.seriesIndex ??= _text(d)?.split('/').first;
      case 'TXXX':
        _txxx(d);
      case 'COMM':
        final c = _comment(d);
        if (c != null && c.isNotEmpty) t.description ??= c;
      case 'APIC':
        _picture(d);
      case 'CHAP':
        final ch = _chapter(d);
        if (ch != null) _chapters[ch.$1] = ch.$2;
      case 'CTOC':
        final toc = _toc(d);
        if (toc != null) {
          _firstToc ??= toc.$1;
          if (toc.$2) _topToc ??= toc.$1;
        }
    }
  }

  void _txxx(Uint8List d) {
    if (d.isEmpty) return;
    final enc = d[0];
    final descEnd = findTerminator(d, 1, enc);
    final key = decodeText(Uint8List.sublistView(d, 1, descEnd), enc).trim().toUpperCase();
    final value = decodeText(
      Uint8List.sublistView(d, skipTerminator(descEnd, enc, d.length)),
      enc,
    ).split('\u0000').first.trim();
    if (value.isEmpty) return;
    applyCustomField(tags, key, value);
  }

  String? _comment(Uint8List d) {
    if (d.length < 4) return null;
    final enc = d[0];
    final descEnd = findTerminator(d, 4, enc);
    final text = decodeText(Uint8List.sublistView(d, skipTerminator(descEnd, enc, d.length)), enc);
    return text.replaceAll('\u0000', '').trim();
  }

  void _picture(Uint8List d) {
    if (d.length < 4) return;
    final enc = d[0];
    int pos;
    String mime;
    if (version == 2) {
      final fmt = latin1.decode(d.sublist(1, 4)).toUpperCase();
      mime = fmt == 'PNG' ? 'image/png' : 'image/jpeg';
      pos = 4;
    } else {
      final mimeEnd = d.indexOf(0, 1);
      if (mimeEnd < 0) return;
      mime = latin1.decode(d.sublist(1, mimeEnd)).toLowerCase();
      if (!mime.contains('/')) mime = mime == 'png' ? 'image/png' : 'image/jpeg';
      pos = mimeEnd + 1;
    }
    if (pos >= d.length) return;
    final type = d[pos];
    final descEnd = findTerminator(d, pos + 1, enc);
    final dataStart = skipTerminator(descEnd, enc, d.length);
    if (dataStart >= d.length) return;
    final isFront = type == 3;
    if (tags.cover == null || (isFront && !_coverIsFront)) {
      tags.cover = Uint8List.fromList(d.sublist(dataStart));
      tags.coverMime = mime;
      _coverIsFront = isFront;
    }
  }

  (String, Chapter)? _chapter(Uint8List d) {
    final idEnd = d.indexOf(0);
    if (idEnd < 0 || idEnd + 17 > d.length) return null;
    final elementId = latin1.decode(d.sublist(0, idEnd));
    final p = idEnd + 1;
    final startMs = u32(d, p);
    final endMs = u32(d, p + 4);
    String? title;
    for (final f in _FrameReader(version).frames(Uint8List.sublistView(d, p + 16), 0)) {
      if (f.id == 'TIT2' || f.id == 'TT2') {
        title = _text(f.data);
        break;
      }
    }
    return (
      elementId,
      Chapter(
        title: (title == null || title.isEmpty) ? 'Chapter ${_chapters.length + 1}' : title,
        start: Duration(milliseconds: startMs),
        end: endMs > startMs ? Duration(milliseconds: endMs) : null,
      ),
    );
  }

  (List<String>, bool)? _toc(Uint8List d) {
    final idEnd = d.indexOf(0);
    if (idEnd < 0 || idEnd + 3 > d.length) return null;
    final flags = d[idEnd + 1];
    final count = d[idEnd + 2];
    var p = idEnd + 3;
    final ids = <String>[];
    for (var i = 0; i < count && p < d.length; i++) {
      final e = d.indexOf(0, p);
      if (e < 0) break;
      ids.add(latin1.decode(d.sublist(p, e)));
      p = e + 1;
    }
    return (ids, (flags & 0x02) != 0);
  }

  List<Chapter> orderedChapters() {
    if (_chapters.isEmpty) return [];
    final order = _topToc ?? _firstToc;
    if (order != null) {
      final ordered = [
        for (final id in order)
          if (_chapters[id] != null) _chapters[id]!,
      ];
      if (ordered.length == _chapters.length) return ordered;
    }
    return _chapters.values.toList()..sort((a, b) => a.start.compareTo(b.start));
  }
}

String? _text(Uint8List d, {bool joinAll = false}) {
  if (d.isEmpty) return null;
  final raw = decodeText(Uint8List.sublistView(d, 1), d[0]);
  final parts = raw.split('\u0000').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
  if (parts.isEmpty) return null;
  return joinAll ? parts.join(', ') : parts.first;
}

String? _genre(String? g) {
  if (g == null) return null;
  final m = RegExp(r'^\((\d+)\)(.*)$').firstMatch(g);
  if (m != null) {
    final rest = m.group(2)!.trim();
    return rest.isNotEmpty ? rest : g;
  }
  return g;
}

Uint8List _deUnsync(Uint8List d) {
  final out = BytesBuilder(copy: false);
  for (var i = 0; i < d.length; i++) {
    out.addByte(d[i]);
    if (d[i] == 0xFF && i + 1 < d.length && d[i + 1] == 0x00) i++;
  }
  return out.toBytes();
}
