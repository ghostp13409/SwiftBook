import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:swiftbook/core/metadata/byte_source.dart';
import 'package:swiftbook/core/metadata/mp3_duration.dart';

import '../../support/id3_builder.dart';

// MPEG-1 Layer III, 128 kbps, 44.1 kHz, no padding. Byte 3 sets the channel mode.
List<int> header({bool mono = false}) => [0xFF, 0xFB, 0x90, mono ? 0xC0 : 0x00];
List<int> be32(int v) => [(v >> 24) & 0xFF, (v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF];

List<int> xingFrame(int frames, {bool mono = false, String tag = 'Xing'}) {
  final sideInfo = mono ? 17 : 32;
  final f = <int>[
    ...header(mono: mono),
    ...List.filled(sideInfo, 0),
    ...ascii.encode(tag),
    ...be32(1),
    ...be32(frames),
  ];
  return [...f, ...List.filled(417 - f.length, 0)];
}

List<int> vbriFrame(int frames) {
  final f = <int>[
    ...header(),
    ...List.filled(32, 0),
    ...ascii.encode('VBRI'),
    0,
    1,
    0,
    0,
    0,
    50,
    ...be32(0),
    ...be32(frames),
  ];
  return [...f, ...List.filled(417 - f.length, 0)];
}

void main() {
  test('returns null when there is no MPEG frame', () async {
    expect(await mp3Duration(MemoryByteSource.fromList(List.filled(100, 0x11))), isNull);
  });

  test('uses the Xing frame count (VBR)', () async {
    // 38282 frames * 1152 / 44100 = 1000.02 s
    final d = await mp3Duration(MemoryByteSource.fromList(xingFrame(38282)));
    expect(d!.inSeconds, 1000);
  });

  test('uses the Info tag (LAME CBR) in a mono file', () async {
    final d = await mp3Duration(MemoryByteSource.fromList(xingFrame(38282, mono: true, tag: 'Info')));
    expect(d!.inSeconds, 1000);
  });

  test('uses the VBRI frame count', () async {
    final d = await mp3Duration(MemoryByteSource.fromList(vbriFrame(38282)));
    expect(d!.inSeconds, 1000);
  });

  test('estimates constant bitrate files from the size after the ID3 tag', () async {
    // 128 kbps = 16000 bytes/s; 160000 bytes of audio = 10 s
    final id3 = Id3Builder(version: 4).text('TIT2', 'x').build(audio: const []);
    final audio = [...header(), ...List.filled(160000 - 4, 0)];
    final d = await mp3Duration(MemoryByteSource.fromList([...id3, ...audio]));
    expect(d, const Duration(seconds: 10));
  });

  test('leaves an ID3v1 tag at the end out of the estimate', () async {
    final audio = [...header(), ...List.filled(160000 - 4, 0)];
    final v1 = [0x54, 0x41, 0x47, ...List.filled(125, 0x20)];
    final d = await mp3Duration(MemoryByteSource.fromList([...audio, ...v1]));
    expect(d, const Duration(seconds: 10));
  });

  test('skips junk before the first frame', () async {
    final d = await mp3Duration(MemoryByteSource.fromList([0, 0, 0, ...xingFrame(38282)]));
    expect(d!.inSeconds, 1000);
  });
}
