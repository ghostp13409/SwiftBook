import 'package:flutter_test/flutter_test.dart';
import 'package:swiftbook/core/metadata/audio_tags.dart';
import 'package:swiftbook/core/metadata/byte_source.dart';
import 'package:swiftbook/core/metadata/id3.dart';

import '../../support/id3_builder.dart';

Future<AudioTags?> read(Id3Builder b) => readId3(MemoryByteSource(b.build()));

void main() {
  test('returns null when the file has no ID3v2 tag', () async {
    final tags = await readId3(MemoryByteSource.fromList([0xFF, 0xFB, 0x90, 0x00, 1, 2, 3, 4, 5, 6]));
    expect(tags, isNull);
  });

  test('reads title, author, album and narrator from v2.4 text frames', () async {
    final tags = await read(Id3Builder(version: 4)
        .text('TIT2', 'Chapter 1')
        .text('TALB', 'The Long Way Home')
        .text('TPE1', 'A. Marlowe')
        .text('TCOM', 'S. Patel')
        .text('TDRC', '2021'));
    expect(tags!.title, 'Chapter 1');
    expect(tags.album, 'The Long Way Home');
    expect(tags.artist, 'A. Marlowe');
    expect(tags.composer, 'S. Patel');
    expect(tags.year, '2021');
  });

  test('reads UTF-16 text in v2.3 tags', () async {
    final tags = await read(Id3Builder(version: 3).text('TIT2', 'Café Noir').text('TPE2', 'Zoë'));
    expect(tags!.title, 'Café Noir');
    expect(tags.albumArtist, 'Zoë');
  });

  test('reads track and disc numbers written as "n/total"', () async {
    final tags = await read(Id3Builder(version: 4).text('TRCK', '3/12').text('TPOS', '2/3'));
    expect(tags!.track, 3);
    expect(tags.disc, 2);
  });

  test('reads narrator and series from TXXX frames', () async {
    final tags = await read(Id3Builder(version: 4)
        .txxx('NARRATOR', 'S. Patel')
        .txxx('SERIES', 'Ashfall')
        .txxx('SERIES-PART', '2'));
    expect(tags!.narrator, 'S. Patel');
    expect(tags.series, 'Ashfall');
    expect(tags.seriesIndex, '2');
  });

  test('reads the comment as the description', () async {
    final tags = await read(Id3Builder(version: 4).comment('A story about the sea.'));
    expect(tags!.description, 'A story about the sea.');
  });

  test('reads the embedded cover picture', () async {
    final tags = await read(Id3Builder(version: 4).picture([1, 2, 3, 4], mime: 'image/png'));
    expect(tags!.cover, [1, 2, 3, 4]);
    expect(tags.coverMime, 'image/png');
  });

  test('reads CHAP chapters in table-of-contents order', () async {
    final tags = await read(Id3Builder(version: 4)
        .chapter('ch1', 60000, 120000, 'Two')
        .chapter('ch0', 0, 60000, 'One')
        .toc(['ch0', 'ch1']));
    expect(tags!.chapters.map((c) => c.title), ['One', 'Two']);
    expect(tags.chapters[1].start, const Duration(minutes: 1));
    expect(tags.chapters[1].end, const Duration(minutes: 2));
  });

  test('sorts CHAP chapters by start time when there is no table of contents', () async {
    final tags = await read(Id3Builder(version: 3)
        .chapter('b', 5000, 9000, 'Second')
        .chapter('a', 0, 5000, 'First'));
    expect(tags!.chapters.map((c) => c.title), ['First', 'Second']);
  });

  test('ignores a frame whose size runs past the tag instead of crashing', () async {
    final bytes = Id3Builder(version: 4).text('TIT2', 'Ok').build();
    // Corrupt: claim the tag is bigger than the file.
    bytes[9] = 0x7F;
    final tags = await readId3(MemoryByteSource(bytes));
    expect(tags!.title, 'Ok');
  });
}
