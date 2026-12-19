import 'package:flutter_test/flutter_test.dart';
import 'package:swiftbook/core/library/book_detector.dart';
import 'package:swiftbook/core/metadata/audio_tags.dart';

const root = '/storage/emulated/0/Audiobooks';

ScannedFile f(
  String rel, {
  int size = 1000,
  int seconds = 600,
  String? title,
  String? album,
  String? artist,
  String? albumArtist,
  String? composer,
  String? narrator,
  String? series,
  String? seriesIndex,
  int? track,
  int? disc,
  List<Chapter> chapters = const [],
  bool cover = false,
}) {
  final t = AudioTags()
    ..title = title
    ..album = album
    ..artist = artist
    ..albumArtist = albumArtist
    ..composer = composer
    ..narrator = narrator
    ..series = series
    ..seriesIndex = seriesIndex
    ..track = track
    ..disc = disc
    ..duration = Duration(seconds: seconds)
    ..chapters = chapters;
  return ScannedFile(path: '$root/$rel', size: size, tags: t, hasCover: cover);
}

List<BookDraft> detect(List<ScannedFile> files, {Map<String, List<String>> images = const {}}) =>
    detectBooks(root, files, imagesByDir: images);

void main() {
  test('a single file in the root is one book named from its tags', () {
    final books = detect([f('Embers.m4b', album: 'Embers', artist: 'J. Okafor')]);
    expect(books, hasLength(1));
    expect(books.single.title, 'Embers');
    expect(books.single.author, 'J. Okafor');
    expect(books.single.files, hasLength(1));
  });

  test('a single untagged file is named after the file', () {
    final books = detect([f('Salt and Sea.mp3')]);
    expect(books.single.title, 'Salt and Sea');
  });

  group('names from folders and files', () {
    test('"Author - Title" folder gives the author and the title', () {
      final b = detect([
        f('Sam Newman - Building Microservices/Part 001.mp3'),
        f('Sam Newman - Building Microservices/Part 002.mp3'),
      ]).single;
      expect(b.title, 'Building Microservices');
      expect(b.author, 'Sam Newman');
    });

    test('"Title - Subtitle" folder keeps both as a title with a colon', () {
      final b = detect([f('How Not to Invest - The ideas and numbers/How Not to Invest.m4b')]).single;
      expect(b.title, 'How Not to Invest: The ideas and numbers');
      expect(b.author, isNull);
    });

    test('"The X - Y" is not read as an author', () {
      final b = detect([f('The Martian - Andy Weir/01.mp3'), f('The Martian - Andy Weir/02.mp3')]).single;
      expect(b.author, isNull);
    });

    test('IDs and years in brackets are dropped from names', () {
      final b = detect([
        f('Yanis Varoufakis - Technofeudalism [B0BYT5ZTP9]/a.mp3'),
        f('Yanis Varoufakis - Technofeudalism [B0BYT5ZTP9]/b.mp3'),
      ]).single;
      expect(b.title, 'Technofeudalism');
      expect(b.author, 'Yanis Varoufakis');
      expect(
        detect([f('Escape From Camp 14 [2013]/x.mp3'), f('Escape From Camp 14 [2013]/y.mp3')]).single.title,
        'Escape From Camp 14',
      );
    });

    test('"_ " in a file name is read as a colon', () {
      expect(
        detect([f("Technofeudalism_ What Killed Capitalism [B0BYT5ZTP9].mp3")]).single.title,
        'Technofeudalism: What Killed Capitalism',
      );
    });

    test('tagged titles are kept, minus "(Unabridged)"', () {
      final b = detect([
        f('Sam Newman - X/a.m4b', album: 'Burned by Billionaires (Unabridged)', artist: 'Chuck Collins'),
      ]).single;
      expect(b.title, 'Burned by Billionaires');
      expect(b.author, 'Chuck Collins');
    });
  });

  test('a folder of chapter files is one book, files in natural order', () {
    final books = detect([
      f('The Long Way Home/Chapter 10.mp3'),
      f('The Long Way Home/Chapter 2.mp3'),
      f('The Long Way Home/Chapter 1.mp3'),
    ]);
    expect(books, hasLength(1));
    expect(books.single.title, 'The Long Way Home');
    expect(books.single.files.map((x) => x.path.split('/').last), ['Chapter 1.mp3', 'Chapter 2.mp3', 'Chapter 10.mp3']);
  });

  test('orders files by disc and track tags when every file has them', () {
    final books = detect([
      f('Book/a.mp3', album: 'Book', disc: 2, track: 1),
      f('Book/b.mp3', album: 'Book', disc: 1, track: 2),
      f('Book/c.mp3', album: 'Book', disc: 1, track: 1),
    ]);
    expect(books.single.files.map((x) => x.path.split('/').last), ['c.mp3', 'b.mp3', 'a.mp3']);
  });

  test('scans folders inside folders and uses Author/Title folders', () {
    final books = detect([
      f('A. Marlowe/The Long Way Home/01.mp3'),
      f('A. Marlowe/The Long Way Home/02.mp3'),
      f('J. Okafor/Embers.m4b', album: 'Embers'),
    ]);
    expect(books.map((b) => b.title), unorderedEquals(['The Long Way Home', 'Embers']));
    final lwh = books.firstWhere((b) => b.title == 'The Long Way Home');
    expect(lwh.author, 'A. Marlowe');
  });

  test('a folder holding several m4b books gives one book per file', () {
    final books = detect([
      f('Ashfall/Cinder.m4b', album: 'Cinder', chapters: _chapters(3)),
      f('Ashfall/Embers.m4b', album: 'Embers', chapters: _chapters(3)),
    ]);
    expect(books.map((b) => b.title), unorderedEquals(['Cinder', 'Embers']));
  });

  test('files in one folder with different album tags are split by album', () {
    final books = detect([
      f('Mixed/a1.mp3', album: 'Alpha', track: 1),
      f('Mixed/a2.mp3', album: 'Alpha', track: 2),
      f('Mixed/b1.mp3', album: 'Beta', track: 1),
    ]);
    expect(books.map((b) => b.title), unorderedEquals(['Alpha', 'Beta']));
    expect(books.firstWhere((b) => b.title == 'Alpha').files, hasLength(2));
  });

  test('CD / Disc / Part subfolders are merged into one book', () {
    final books = detect([
      f('Orbit Theory/CD 2/01.mp3'),
      f('Orbit Theory/CD 1/02.mp3'),
      f('Orbit Theory/CD 1/01.mp3'),
      f('Orbit Theory/CD 10/01.mp3'),
    ]);
    expect(books, hasLength(1));
    expect(books.single.title, 'Orbit Theory');
    expect(books.single.files.map((x) => x.path.substring(root.length + 1)), [
      'Orbit Theory/CD 1/01.mp3',
      'Orbit Theory/CD 1/02.mp3',
      'Orbit Theory/CD 2/01.mp3',
      'Orbit Theory/CD 10/01.mp3',
    ]);
  });

  test('repeated file names in disc folders get their folder in the chapter title', () {
    final books = detect([f('Book/CD 1/01.mp3'), f('Book/CD 1/02.mp3'), f('Book/CD 2/01.mp3')]);
    expect(books.single.chapters.map((c) => c.title), ['CD 1 · 01', 'CD 1 · 02', 'CD 2 · 01']);
  });

  test('chapters of a multi-file book are its files, with running start times', () {
    final books = detect([
      f('Book/01.mp3', seconds: 100, title: 'Opening'),
      f('Book/02.mp3', seconds: 200, title: 'Middle'),
      f('Book/03.mp3', seconds: 50),
    ]);
    final b = books.single;
    expect(b.duration, const Duration(seconds: 350));
    expect(b.chapters.map((c) => c.title), ['Opening', 'Middle', '03']);
    expect(b.chapters.map((c) => c.start.inSeconds), [0, 100, 300]);
    expect(b.chapters[1].fileIndex, 1);
  });

  test('chapter titles fall back to file names when every file has the same title tag', () {
    final books = detect([f('Book/Part 1.mp3', title: 'Book'), f('Book/Part 2.mp3', title: 'Book')]);
    expect(books.single.chapters.map((c) => c.title), ['Part 1', 'Part 2']);
  });

  test('embedded chapters inside a file are used and offset by earlier files', () {
    final books = detect([
      f('Two Parts/1.m4b', album: 'Two Parts', track: 1, seconds: 100, chapters: _chapters(2, each: 50)),
      f('Two Parts/2.m4b', album: 'Two Parts', track: 2, seconds: 100, chapters: _chapters(2, each: 50)),
    ]);
    final b = books.single;
    expect(b.chapters, hasLength(4));
    expect(b.chapters.map((c) => c.start.inSeconds), [0, 50, 100, 150]);
    expect(b.chapters[3].fileIndex, 1);
    expect(b.chapters[3].startInFile, const Duration(seconds: 50));
  });

  test('uses narrator tag, else composer, for the narrator', () {
    expect(detect([f('a.mp3', narrator: 'N')]).single.narrator, 'N');
    expect(detect([f('b.mp3', composer: 'C')]).single.narrator, 'C');
  });

  test('prefers album artist for the author and keeps series info', () {
    final b = detect([f('x.m4b', album: 'X', artist: 'Reader', albumArtist: 'Writer', series: 'S', seriesIndex: '3')])
        .single;
    expect(b.author, 'Writer');
    expect(b.series, 'S');
    expect(b.seriesIndex, '3');
  });

  test('picks a folder image as the cover when no file has one', () {
    final books = detect(
      [f('Book/01.mp3'), f('Book/02.mp3')],
      images: {
        '$root/Book': ['$root/Book/back.jpg', '$root/Book/cover.jpg'],
      },
    );
    expect(books.single.coverPath, '$root/Book/cover.jpg');
  });

  test('marks the first file with an embedded cover', () {
    final books = detect([f('Book/01.mp3'), f('Book/02.mp3', cover: true)]);
    expect(books.single.embeddedCoverFile, 1);
  });

  test('the fingerprint ignores where the book lives but changes with its files', () {
    final a = detect([f('Old/Book/01.mp3', size: 10), f('Old/Book/02.mp3', size: 20)]).single;
    final moved = detectBooks('/sdcard/New', [
      ScannedFile(path: '/sdcard/New/Book/01.mp3', size: 10, tags: AudioTags()),
      ScannedFile(path: '/sdcard/New/Book/02.mp3', size: 20, tags: AudioTags()),
    ]).single;
    final changed = detect([f('Old/Book/01.mp3', size: 10), f('Old/Book/02.mp3', size: 21)]).single;
    expect(moved.fingerprint, a.fingerprint);
    expect(changed.fingerprint, isNot(a.fingerprint));
  });

  test('ignores folders without audio', () {
    expect(detect([]), isEmpty);
  });
}

List<Chapter> _chapters(int n, {int each = 60}) => [
  for (var i = 0; i < n; i++)
    Chapter(
      title: 'C${i + 1}',
      start: Duration(seconds: i * each),
      end: Duration(seconds: (i + 1) * each),
    ),
];
