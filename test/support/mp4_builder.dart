import 'dart:convert';
import 'dart:typed_data';

/// Minimal MP4 box writer for tests.
List<int> box(String type, List<int> body) => [..._u32(8 + body.length), ...latin1.encode(type), ...body];

List<int> fullBox(String type, int version, List<int> body) => box(type, [version, 0, 0, 0, ...body]);

List<int> _u32(int v) => [(v >> 24) & 0xFF, (v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF];
List<int> _u16(int v) => [(v >> 8) & 0xFF, v & 0xFF];
List<int> _u64(int v) => [..._u32(v ~/ 0x100000000), ..._u32(v % 0x100000000)];

List<int> u32(int v) => _u32(v);

/// An iTunes-style text item, e.g. ilstText('©nam', 'Title').
List<int> ilstText(String type, String value) =>
    box(type, box('data', [0, 0, 0, 1, 0, 0, 0, 0, ...utf8.encode(value)]));

List<int> ilstPair(String type, int n, int total) =>
    box(type, box('data', [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, ..._u16(n), ..._u16(total), 0, 0]));

List<int> ilstCover(List<int> image, {bool png = false}) =>
    box('covr', box('data', [0, 0, 0, png ? 14 : 13, 0, 0, 0, 0, ...image]));

List<int> ilstFreeform(String name, String value) => box('----', [
  ...fullBox('mean', 0, ascii.encode('com.apple.iTunes')),
  ...fullBox('name', 0, utf8.encode(name)),
  ...box('data', [0, 0, 0, 1, 0, 0, 0, 0, ...utf8.encode(value)]),
]);

List<int> mvhd({required int timescale, required int duration, int version = 0}) => fullBox('mvhd', version, [
  if (version == 1) ...[
    ..._u64(0),
    ..._u64(0),
    ..._u32(timescale),
    ..._u64(duration),
  ] else ...[
    ..._u32(0),
    ..._u32(0),
    ..._u32(timescale),
    ..._u32(duration),
  ],
  ...List.filled(80, 0),
]);

/// Nero chapter list: [(start in 100ns units, title)].
List<int> chpl(List<(int, String)> chapters) => fullBox('chpl', 1, [
  0, 0, 0, 0, // reserved
  chapters.length,
  for (final (start, title) in chapters) ...[..._u64(start), utf8.encode(title).length, ...utf8.encode(title)],
]);

List<int> udtaWithMeta(List<int> ilstItems, {List<int> extra = const []}) => box('udta', [
  ...fullBox('meta', 0, [
    ...fullBox('hdlr', 0, [0, 0, 0, 0, ...ascii.encode('mdir'), ...List.filled(12, 0), 0]),
    ...box('ilst', ilstItems),
  ]),
  ...extra,
]);

List<int> ftyp() => box('ftyp', [...ascii.encode('M4B '), 0, 0, 0, 0, ...ascii.encode('isomM4B ')]);

/// A complete file: ftyp, then moov and mdat in either order.
Uint8List mp4File({required List<int> moovBody, List<int> mdatBody = const [1, 2, 3, 4], bool moovAtEnd = false}) {
  final moov = box('moov', moovBody);
  final mdat = box('mdat', mdatBody);
  return Uint8List.fromList([...ftyp(), if (!moovAtEnd) ...moov, ...mdat, if (moovAtEnd) ...moov]);
}

/// Builds a file with an audio track (id 1) that points to a QuickTime
/// text chapter track (id 2), the layout Audible and iTunes use.
Uint8List mp4WithChapterTrack(
  List<(int durationMs, String title)> chapters, {
  List<int> ilst = const [],
  List<(int, String)>? nero,
}) {
  // mdat payload: each sample is u16 length + text + 'encd' atom.
  final samples = <List<int>>[
    for (final (_, title) in chapters)
      [
        ..._u16(utf8.encode(title).length),
        ...utf8.encode(title),
        ...box('encd', [0, 0, 1, 0]),
      ],
  ];
  final total = chapters.fold<int>(0, (a, c) => a + c.$1);

  List<int> buildMoov(int mdatDataOffset) {
    final offsets = <int>[];
    var off = mdatDataOffset;
    for (final s in samples) {
      offsets.add(off);
      off += s.length;
    }
    final audioTrak = box('trak', [
      ...fullBox('tkhd', 0, [..._u32(0), ..._u32(0), ..._u32(1), ...List.filled(72, 0)]),
      ...box('tref', box('chap', _u32(2))),
      ...box('mdia', [
        ...fullBox('mdhd', 0, [..._u32(0), ..._u32(0), ..._u32(44100), ..._u32(total * 44), 0, 0, 0, 0]),
        ...fullBox('hdlr', 0, [0, 0, 0, 0, ...ascii.encode('soun'), ...List.filled(12, 0), 0]),
      ]),
    ]);
    final textTrak = box('trak', [
      ...fullBox('tkhd', 0, [..._u32(0), ..._u32(0), ..._u32(2), ...List.filled(72, 0)]),
      ...box('mdia', [
        ...fullBox('mdhd', 0, [..._u32(0), ..._u32(0), ..._u32(1000), ..._u32(total), 0, 0, 0, 0]),
        ...fullBox('hdlr', 0, [0, 0, 0, 0, ...ascii.encode('text'), ...List.filled(12, 0), 0]),
        ...box(
          'minf',
          box('stbl', [
            ...fullBox('stts', 0, [
              ..._u32(chapters.length),
              for (final c in chapters) ...[..._u32(1), ..._u32(c.$1)],
            ]),
            ...fullBox('stsc', 0, [..._u32(1), ..._u32(1), ..._u32(1), ..._u32(1)]),
            ...fullBox('stsz', 0, [..._u32(0), ..._u32(samples.length), for (final s in samples) ..._u32(s.length)]),
            ...fullBox('stco', 0, [..._u32(offsets.length), for (final o in offsets) ..._u32(o)]),
          ]),
        ),
      ]),
    ]);
    return [
      ...mvhd(timescale: 1000, duration: total),
      ...audioTrak,
      ...textTrak,
      if (ilst.isNotEmpty || nero != null) ...udtaWithMeta(ilst, extra: nero == null ? const [] : chpl(nero)),
    ];
  }

  // moov goes after mdat so sample offsets don't depend on moov size.
  final head = ftyp();
  final mdatBody = [for (final s in samples) ...s];
  final mdatDataOffset = head.length + 8;
  return Uint8List.fromList([...head, ...box('mdat', mdatBody), ...box('moov', buildMoov(mdatDataOffset))]);
}
