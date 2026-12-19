import 'package:flutter_test/flutter_test.dart';
import 'package:swiftbook/core/library/book_detector.dart';
import 'package:swiftbook/core/playback/book_timeline.dart';

Duration s(int x) => Duration(seconds: x);

/// Two files of 100 s and 200 s. Chapters: file 1 is one chapter, file 2 has two (at 0 and 120).
BookTimeline timeline() => BookTimeline(
      files: [s(100), s(200)],
      chapters: [
        BookChapter(title: 'One', start: s(0), fileIndex: 0, startInFile: s(0)),
        BookChapter(title: 'Two', start: s(100), fileIndex: 1, startInFile: s(0)),
        BookChapter(title: 'Three', start: s(220), fileIndex: 1, startInFile: s(120)),
      ],
    );

void main() {
  test('total duration is the sum of the files', () {
    expect(timeline().total, s(300));
  });

  test('converts between book position and file position', () {
    final t = timeline();
    expect(t.toFile(s(150)), (1, s(50)));
    expect(t.toFile(s(0)), (0, s(0)));
    expect(t.toBook(1, s(50)), s(150));
  });

  test('a position at a file boundary belongs to the next file', () {
    expect(timeline().toFile(s(100)), (1, s(0)));
  });

  test('positions past the end clamp to the end of the last file', () {
    expect(timeline().toFile(s(999)), (1, s(200)));
  });

  test('finds the chapter for a position', () {
    final t = timeline();
    expect(t.chapterAt(s(50)), 0);
    expect(t.chapterAt(s(100)), 1);
    expect(t.chapterAt(s(299)), 2);
  });

  test('chapter bounds come from the next chapter or the end of the book', () {
    final t = timeline();
    expect(t.chapterBounds(1), (s(100), s(220)));
    expect(t.chapterBounds(2), (s(220), s(300)));
  });

  test('skip back and forward cross files and clamp at the ends', () {
    final t = timeline();
    expect(t.skip(s(110), -s(30)), s(80));
    expect(t.skip(s(10), -s(30)), s(0));
    expect(t.skip(s(290), s(30)), s(300));
  });

  test('next chapter jumps to the next chapter start, and stays put on the last', () {
    final t = timeline();
    expect(t.nextChapter(s(50)), s(100));
    expect(t.nextChapter(s(250)), isNull);
  });

  test('previous chapter restarts the current chapter after the first 3 seconds', () {
    final t = timeline();
    expect(t.previousChapter(s(150)), s(100));
    expect(t.previousChapter(s(102)), s(0));
    expect(t.previousChapter(s(1)), s(0));
  });

  test('a book without chapters uses its files as chapters', () {
    final t = BookTimeline(files: [s(10), s(20)], chapters: const []);
    expect(t.chapterCount, 2);
    expect(t.chapterBounds(1), (s(10), s(30)));
    expect(t.nextChapter(s(5)), s(10));
  });

  test('a single file without chapters has one chapter covering the book', () {
    final t = BookTimeline(files: [s(10)], chapters: const []);
    expect(t.chapterCount, 1);
    expect(t.nextChapter(s(5)), isNull);
  });
}
