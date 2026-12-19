import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:swiftbook/core/metadata/byte_source.dart';
import 'package:swiftbook/core/metadata/tag_reader.dart';

import '../../support/id3_builder.dart';
import '../../support/mp4_builder.dart';
import '../../support/vorbis_builder.dart';

List<int> be32(int v) => [(v >> 24) & 0xFF, (v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF];

void main() {
  test('reads an MP3 with ID3 and fills duration from the Xing header', () async {
    final frame = <int>[
      0xFF,
      0xFB,
      0x90,
      0x00,
      ...List.filled(32, 0),
      ...ascii.encode('Xing'),
      ...be32(1),
      ...be32(38282),
    ];
    final bytes = Id3Builder(version: 4).text('TIT2', 'One').build(audio: [...frame, ...List.filled(400, 0)]);
    final t = await readTags(MemoryByteSource(bytes));
    expect(t.title, 'One');
    expect(t.duration!.inSeconds, 1000);
  });

  test('picks the reader from the content, not the file name', () async {
    final m4b = mp4File(moovBody: [...mvhd(timescale: 1000, duration: 2000), ...udtaWithMeta(ilstText('©nam', 'Mp4'))]);
    expect((await readTags(MemoryByteSource(m4b))).title, 'Mp4');
    final flac = flacFile(
      sampleRate: 1000,
      totalSamples: 3000,
      blocks: [
        (4, vorbisComments(['TITLE=Flac'])),
      ],
    );
    expect((await readTags(MemoryByteSource(flac))).title, 'Flac');
    final ogg = oggFile([
      opusHead(),
      opusTags(['TITLE=Ogg']),
    ], lastGranule: 48000 + 312);
    expect((await readTags(MemoryByteSource(ogg))).title, 'Ogg');
  });

  test('returns empty tags for a file it cannot read', () async {
    final t = await readTags(MemoryByteSource.fromList(List.filled(64, 0x42)));
    expect(t.title, isNull);
    expect(t.chapters, isEmpty);
  });
}
