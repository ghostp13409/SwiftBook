import 'package:flutter_test/flutter_test.dart';
import 'package:swiftbook/core/metadata/byte_source.dart';
import 'package:swiftbook/core/metadata/mp4.dart';

import '../../support/mp4_builder.dart';

void main() {
  test('returns null for a file that is not MP4', () async {
    expect(await readMp4(MemoryByteSource.fromList([0x49, 0x44, 0x33, 4, 0, 0, 0, 0, 0, 0, 0, 0])), isNull);
  });

  test('reads iTunes tags, track numbers and duration', () async {
    final file = mp4File(
      moovBody: [
        ...mvhd(timescale: 1000, duration: 3723000),
        ...udtaWithMeta([
          ...ilstText('©nam', 'Embers'),
          ...ilstText('©alb', 'Embers'),
          ...ilstText('©ART', 'J. Okafor'),
          ...ilstText('aART', 'J. Okafor'),
          ...ilstText('©wrt', 'K. Lee'),
          ...ilstText('©day', '2019-05-01'),
          ...ilstText('©gen', 'Fantasy'),
          ...ilstText('desc', 'Book two.'),
          ...ilstPair('trkn', 1, 1),
          ...ilstPair('disk', 2, 3),
        ]),
      ],
    );
    final t = (await readMp4(MemoryByteSource(file)))!;
    expect(t.title, 'Embers');
    expect(t.album, 'Embers');
    expect(t.artist, 'J. Okafor');
    expect(t.albumArtist, 'J. Okafor');
    expect(t.composer, 'K. Lee');
    expect(t.year, '2019');
    expect(t.genre, 'Fantasy');
    expect(t.description, 'Book two.');
    expect(t.track, 1);
    expect(t.disc, 2);
    expect(t.duration, const Duration(hours: 1, minutes: 2, seconds: 3));
  });

  test('reads 64-bit mvhd duration (version 1)', () async {
    final file = mp4File(moovBody: mvhd(timescale: 600, duration: 600 * 40000, version: 1));
    final t = (await readMp4(MemoryByteSource(file)))!;
    expect(t.duration, const Duration(seconds: 40000));
  });

  test('finds moov when it comes after mdat', () async {
    final file = mp4File(
      moovBody: [...mvhd(timescale: 1000, duration: 5000), ...udtaWithMeta(ilstText('©nam', 'Late'))],
      mdatBody: List.filled(5000, 7),
      moovAtEnd: true,
    );
    expect((await readMp4(MemoryByteSource(file)))!.title, 'Late');
  });

  test('reads the cover and narrator / series freeform fields', () async {
    final file = mp4File(
      moovBody: [
        ...mvhd(timescale: 1000, duration: 1000),
        ...udtaWithMeta([
          ...ilstCover([9, 8, 7], png: true),
          ...ilstFreeform('NARRATOR', 'S. Patel'),
          ...ilstFreeform('SERIES', 'Ashfall'),
          ...ilstFreeform('SERIES-PART', '2'),
        ]),
      ],
    );
    final t = (await readMp4(MemoryByteSource(file)))!;
    expect(t.cover, [9, 8, 7]);
    expect(t.coverMime, 'image/png');
    expect(t.narrator, 'S. Patel');
    expect(t.series, 'Ashfall');
    expect(t.seriesIndex, '2');
  });

  test('reads Nero chpl chapters with end times from the next chapter', () async {
    final file = mp4File(
      moovBody: [
        ...mvhd(timescale: 1000, duration: 30000),
        ...udtaWithMeta([], extra: chpl([(0, 'Opening'), (100000000, 'Middle'), (200000000, 'End')])),
      ],
    );
    final ch = (await readMp4(MemoryByteSource(file)))!.chapters;
    expect(ch.map((c) => c.title), ['Opening', 'Middle', 'End']);
    expect(ch[1].start, const Duration(seconds: 10));
    expect(ch[1].end, const Duration(seconds: 20));
    expect(ch[2].end, const Duration(seconds: 30));
  });

  test('reads QuickTime chapter track titles and start times', () async {
    final file = mp4WithChapterTrack([(60000, 'Prologue'), (90000, 'One'), (30000, 'Two')]);
    final ch = (await readMp4(MemoryByteSource(file)))!.chapters;
    expect(ch.map((c) => c.title), ['Prologue', 'One', 'Two']);
    expect(ch.map((c) => c.start.inMilliseconds), [0, 60000, 150000]);
    expect(ch.last.end, const Duration(milliseconds: 180000));
  });

  test('prefers the QuickTime chapter track over chpl when both exist', () async {
    final file = mp4WithChapterTrack([(1000, 'Track A'), (1000, 'Track B')], nero: [(0, 'Nero only')]);
    final ch = (await readMp4(MemoryByteSource(file)))!.chapters;
    expect(ch.map((c) => c.title), ['Track A', 'Track B']);
  });

  test('survives a truncated file', () async {
    final file = mp4File(moovBody: [...mvhd(timescale: 1000, duration: 1000), ...udtaWithMeta(ilstText('©nam', 'X'))]);
    final cut = file.sublist(0, file.length - 10);
    expect(() => readMp4(MemoryByteSource(cut)), returnsNormally);
  });
}
