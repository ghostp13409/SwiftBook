import 'package:flutter_test/flutter_test.dart';
import 'package:swiftbook/core/metadata/byte_source.dart';
import 'package:swiftbook/core/metadata/flac.dart';
import 'package:swiftbook/core/metadata/ogg.dart';

import '../../support/id3_builder.dart';
import '../../support/vorbis_builder.dart';

void main() {
  group('FLAC', () {
    test('returns null for a non-FLAC file', () async {
      expect(await readFlac(MemoryByteSource.fromList([1, 2, 3, 4, 5, 6, 7, 8])), isNull);
    });

    test('reads duration from STREAMINFO', () async {
      final f = flacFile(sampleRate: 44100, totalSamples: 44100 * 90);
      expect((await readFlac(MemoryByteSource(f)))!.duration, const Duration(seconds: 90));
    });

    test('reads Vorbis comments including narrator and series', () async {
      final f = flacFile(
        sampleRate: 44100,
        totalSamples: 44100,
        blocks: [
          (
            4,
            vorbisComments([
              'TITLE=Quiet Rivers',
              'ALBUM=Quiet Rivers',
              'ARTIST=L. Haddad',
              'ALBUMARTIST=L. Haddad',
              'NARRATOR=M. Ruiz',
              'SERIES=Rivers',
              'SERIES-PART=1',
              'DATE=2020-03-02',
              'TRACKNUMBER=4/10',
              'DISCNUMBER=1',
              'description=Calm.',
            ]),
          ),
        ],
      );
      final t = (await readFlac(MemoryByteSource(f)))!;
      expect(t.title, 'Quiet Rivers');
      expect(t.album, 'Quiet Rivers');
      expect(t.artist, 'L. Haddad');
      expect(t.albumArtist, 'L. Haddad');
      expect(t.narrator, 'M. Ruiz');
      expect(t.series, 'Rivers');
      expect(t.seriesIndex, '1');
      expect(t.year, '2020');
      expect(t.track, 4);
      expect(t.disc, 1);
      expect(t.description, 'Calm.');
    });

    test('reads the PICTURE block as the cover', () async {
      final f = flacFile(
        sampleRate: 8000,
        totalSamples: 8000,
        blocks: [
          (6, flacPicture([5, 6, 7], mime: 'image/png')),
        ],
      );
      final t = (await readFlac(MemoryByteSource(f)))!;
      expect(t.cover, [5, 6, 7]);
      expect(t.coverMime, 'image/png');
    });

    test('reads CHAPTERxxx chapters', () async {
      final f = flacFile(
        sampleRate: 1000,
        totalSamples: 1000 * 600,
        blocks: [
          (
            4,
            vorbisComments([
              'CHAPTER001=00:00:00.000',
              'CHAPTER001NAME=Start',
              'CHAPTER002=00:05:30.500',
              'CHAPTER002NAME=Later',
            ]),
          ),
        ],
      );
      final ch = (await readFlac(MemoryByteSource(f)))!.chapters;
      expect(ch.map((c) => c.title), ['Start', 'Later']);
      expect(ch[1].start, const Duration(minutes: 5, seconds: 30, milliseconds: 500));
      expect(ch[0].end, ch[1].start);
      expect(ch[1].end, const Duration(minutes: 10));
    });

    test('skips an ID3 tag in front of the FLAC stream', () async {
      final id3 = Id3Builder(version: 4).text('TIT2', 'ignored').build(audio: const []);
      final f = flacFile(sampleRate: 1000, totalSamples: 2000);
      final t = (await readFlac(MemoryByteSource.fromList([...id3, ...f])))!;
      expect(t.duration, const Duration(seconds: 2));
    });
  });

  group('Ogg', () {
    test('returns null for a non-Ogg file', () async {
      expect(await readOgg(MemoryByteSource.fromList([1, 2, 3, 4, 5, 6, 7, 8])), isNull);
    });

    test('reads Opus tags and duration (granule minus pre-skip, at 48 kHz)', () async {
      final f = oggFile([
        opusHead(preSkip: 312),
        opusTags(['TITLE=Salt & Sea', 'ARTIST=R. Ibsen']),
        List.filled(50, 1),
      ], lastGranule: 312 + 48000 * 75);
      final t = (await readOgg(MemoryByteSource(f)))!;
      expect(t.title, 'Salt & Sea');
      expect(t.artist, 'R. Ibsen');
      expect(t.duration, const Duration(seconds: 75));
    });

    test('reads Vorbis tags when the comment packet spans several pages', () async {
      final long = 'x' * 900;
      final f = oggFile(
        [
          vorbisIdHeader(22050),
          vorbisCommentHeader(['TITLE=Orbit Theory', 'DESCRIPTION=$long']),
          List.filled(10, 0),
        ],
        lastGranule: 22050 * 30,
        pageMax: 255,
      );
      final t = (await readOgg(MemoryByteSource(f)))!;
      expect(t.title, 'Orbit Theory');
      expect(t.description, long);
      expect(t.duration, const Duration(seconds: 30));
    });

    test('reads METADATA_BLOCK_PICTURE as the cover', () async {
      final f = oggFile([
        opusHead(),
        opusTags([
          'METADATA_BLOCK_PICTURE=${pictureBlockBase64([1, 2, 3])}',
        ]),
      ], lastGranule: 48000);
      expect((await readOgg(MemoryByteSource(f)))!.cover, [1, 2, 3]);
    });
  });
}
