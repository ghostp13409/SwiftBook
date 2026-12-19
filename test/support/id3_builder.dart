import 'dart:convert';
import 'dart:typed_data';

/// Builds ID3v2.3 / v2.4 tags in memory for tests.
class Id3Builder {
  Id3Builder({this.version = 3});

  final int version;
  final List<int> _frames = [];

  Id3Builder text(String id, String value) {
    // encoding 3 (UTF-8) for v2.4, 1 (UTF-16 with BOM) for v2.3
    final body = <int>[];
    if (version == 4) {
      body
        ..add(3)
        ..addAll(utf8.encode(value));
    } else {
      body
        ..add(1)
        ..addAll(_utf16Bom(value));
    }
    _frames.addAll(_frame(id, body));
    return this;
  }

  Id3Builder txxx(String description, String value) {
    final body = <int>[3, ...utf8.encode(description), 0, ...utf8.encode(value)];
    _frames.addAll(_frame('TXXX', body));
    return this;
  }

  Id3Builder comment(String value) {
    final body = <int>[3, ...ascii.encode('eng'), 0, ...utf8.encode(value)];
    _frames.addAll(_frame('COMM', body));
    return this;
  }

  Id3Builder picture(List<int> image, {String mime = 'image/jpeg', int type = 3}) {
    final body = <int>[0, ...ascii.encode(mime), 0, type, 0, ...image];
    _frames.addAll(_frame('APIC', body));
    return this;
  }

  /// A CHAP frame with an embedded TIT2 title sub-frame.
  Id3Builder chapter(String elementId, int startMs, int endMs, String title) {
    final sub = _frame('TIT2', [3, ...utf8.encode(title)]);
    final body = <int>[
      ...ascii.encode(elementId),
      0,
      ..._u32(startMs),
      ..._u32(endMs),
      0xFF,
      0xFF,
      0xFF,
      0xFF,
      0xFF,
      0xFF,
      0xFF,
      0xFF,
      ...sub,
    ];
    _frames.addAll(_frame('CHAP', body));
    return this;
  }

  /// A CTOC frame listing chapter element ids in play order.
  Id3Builder toc(List<String> childIds) {
    final body = <int>[
      ...ascii.encode('toc'),
      0,
      0x03, // top-level + ordered
      childIds.length,
      for (final id in childIds) ...[...ascii.encode(id), 0],
    ];
    _frames.addAll(_frame('CTOC', body));
    return this;
  }

  /// The tag followed by [audio] bytes (a fake audio payload).
  Uint8List build({List<int> audio = const [0xFF, 0xFB, 0x90, 0x00]}) {
    final size = _frames.length;
    return Uint8List.fromList([
      ...ascii.encode('ID3'),
      version,
      0,
      0, // flags
      ..._syncsafe(size),
      ..._frames,
      ...audio,
    ]);
  }

  List<int> _frame(String id, List<int> body) => [
    ...ascii.encode(id),
    ...(version == 4 ? _syncsafe(body.length) : _u32(body.length)),
    0,
    0,
    ...body,
  ];

  static List<int> _utf16Bom(String s) {
    final out = <int>[0xFF, 0xFE];
    for (final unit in s.codeUnits) {
      out
        ..add(unit & 0xFF)
        ..add(unit >> 8);
    }
    return out;
  }

  static List<int> _u32(int v) => [(v >> 24) & 0xFF, (v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF];

  static List<int> _syncsafe(int v) => [(v >> 21) & 0x7F, (v >> 14) & 0x7F, (v >> 7) & 0x7F, v & 0x7F];
}
