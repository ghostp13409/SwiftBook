import '../library/book_detector.dart';

/// Position maths for one book: whole-book time versus (file, time in file),
/// chapters, skips. Books without chapter data use their files as chapters.
class BookTimeline {
  BookTimeline({required List<Duration> files, required List<BookChapter> chapters})
      : files = List.unmodifiable(files),
        _starts = _fileStarts(files),
        chapters = List.unmodifiable(chapters.isNotEmpty ? chapters : _fileChapters(files));

  final List<Duration> files;
  final List<BookChapter> chapters;
  final List<Duration> _starts;

  /// Within this much of a chapter's start, "previous" goes to the chapter before.
  static const restartThreshold = Duration(seconds: 3);

  Duration get total => files.fold(Duration.zero, (a, b) => a + b);
  int get chapterCount => chapters.length;

  (int, Duration) toFile(Duration position) {
    if (files.isEmpty) return (0, Duration.zero);
    final p = _clamp(position);
    for (var i = 0; i < files.length; i++) {
      if (p < _starts[i] + files[i]) return (i, p - _starts[i]);
    }
    return (files.length - 1, files.last);
  }

  Duration toBook(int fileIndex, Duration inFile) {
    if (files.isEmpty) return Duration.zero;
    final i = fileIndex.clamp(0, files.length - 1);
    return _clamp(_starts[i] + inFile);
  }

  int chapterAt(Duration position) {
    if (chapters.isEmpty) return -1;
    var found = 0;
    for (var i = 0; i < chapters.length; i++) {
      if (chapters[i].start <= position) found = i;
    }
    return found;
  }

  (Duration, Duration) chapterBounds(int index) {
    final start = chapters[index].start;
    final end = index + 1 < chapters.length ? chapters[index + 1].start : total;
    return (start, end);
  }

  Duration skip(Duration position, Duration by) => _clamp(position + by);

  Duration? nextChapter(Duration position) {
    final i = chapterAt(position);
    if (i < 0 || i + 1 >= chapters.length) return null;
    return chapters[i + 1].start;
  }

  Duration? previousChapter(Duration position) {
    final i = chapterAt(position);
    if (i < 0) return Duration.zero;
    final start = chapters[i].start;
    if (position - start > restartThreshold || i == 0) return start;
    return chapters[i - 1].start;
  }

  Duration _clamp(Duration p) {
    if (p < Duration.zero) return Duration.zero;
    final t = total;
    return p > t ? t : p;
  }

  static List<Duration> _fileStarts(List<Duration> files) {
    final out = <Duration>[];
    var at = Duration.zero;
    for (final f in files) {
      out.add(at);
      at += f;
    }
    return out;
  }

  static List<BookChapter> _fileChapters(List<Duration> files) {
    final out = <BookChapter>[];
    var at = Duration.zero;
    for (var i = 0; i < files.length; i++) {
      out.add(BookChapter(title: 'Part ${i + 1}', start: at, fileIndex: i, startInFile: Duration.zero));
      at += files[i];
    }
    return out;
  }
}
