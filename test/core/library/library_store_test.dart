import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swiftbook/core/library/book_detector.dart';
import 'package:swiftbook/core/library/library_store.dart';

const root = '/sdcard/Audiobooks';

BookDraft draft(String folder, List<(String name, int size, int seconds)> files, {String? title}) {
  final b = BookDraft()
    ..path = '$root/$folder'
    ..title = title ?? folder;
  var offset = Duration.zero;
  for (var i = 0; i < files.length; i++) {
    final (name, size, seconds) = files[i];
    b.files.add(BookFile('$root/$folder/$name', size, Duration(seconds: seconds)));
    b.chapters.add(BookChapter(title: name, start: offset, fileIndex: i, startInFile: Duration.zero));
    offset += Duration(seconds: seconds);
  }
  b.duration = offset;
  b.fingerprint = files.map((f) => '${f.$1}|${f.$2}').join(',');
  return b;
}

void main() {
  late LibraryStore store;
  setUp(() => store = LibraryStore.inMemory());
  tearDown(() => store.close());

  test('a scan adds books with their files and chapters', () {
    final r = store.syncScan(root, [
      draft('A', [('1.mp3', 10, 100), ('2.mp3', 20, 200)]),
    ]);
    expect(r.added, 1);
    final b = store.books().single;
    expect(b.title, 'A');
    expect(b.files.map((f) => f.duration.inSeconds), [100, 200]);
    expect(b.chapters, hasLength(2));
    expect(b.duration, const Duration(seconds: 300));
  });

  test('rescanning the same files keeps the same book and id', () {
    store.syncScan(root, [
      draft('A', [('1.mp3', 10, 100)]),
    ]);
    final id = store.books().single.id;
    final r = store.syncScan(root, [
      draft('A', [('1.mp3', 10, 100)]),
    ]);
    expect(r.added, 0);
    expect(store.books().single.id, id);
  });

  test('saves and reads back the position', () {
    store.syncScan(root, [
      draft('A', [('1.mp3', 10, 100), ('2.mp3', 20, 200)]),
    ]);
    final id = store.books().single.id;
    store.saveProgress(id, fileIndex: 1, positionInFile: const Duration(seconds: 42));
    final p = store.progress(id)!;
    expect(p.fileIndex, 1);
    expect(p.positionInFile, const Duration(seconds: 42));
    expect(p.position, const Duration(seconds: 142));
  });

  test('a moved folder keeps its id and progress', () {
    store.syncScan(root, [
      draft('Old', [('1.mp3', 10, 100)]),
    ]);
    final id = store.books().single.id;
    store.saveProgress(id, fileIndex: 0, positionInFile: const Duration(seconds: 30));

    final moved = draft('New/Place', [('1.mp3', 10, 100)]);
    store.syncScan(root, [moved]);
    final b = store.books().single;
    expect(b.id, id);
    expect(b.path, '$root/New/Place');
    expect(store.progress(id)!.positionInFile, const Duration(seconds: 30));
  });

  test('changed files in the same folder keep the book, and progress follows the file name', () {
    store.syncScan(root, [
      draft('A', [('1.mp3', 10, 100), ('2.mp3', 20, 200)]),
    ]);
    final id = store.books().single.id;
    store.saveProgress(id, fileIndex: 1, positionInFile: const Duration(seconds: 50));

    // A new first file appears; "2.mp3" is now the third file.
    store.syncScan(root, [
      draft('A', [('0.mp3', 5, 60), ('1.mp3', 10, 100), ('2.mp3', 20, 200)]),
    ]);
    expect(store.books().single.id, id);
    final p = store.progress(id)!;
    expect(p.fileIndex, 2);
    expect(p.positionInFile, const Duration(seconds: 50));
    expect(p.position, const Duration(seconds: 210));
  });

  test('a book missing from a scan is kept with its progress and comes back with the same id', () {
    store.syncScan(root, [
      draft('A', [('1.mp3', 10, 100)]),
      draft('B', [('1.mp3', 11, 100)]),
    ]);
    final a = store.books().firstWhere((b) => b.title == 'A').id;
    store.saveProgress(a, fileIndex: 0, positionInFile: const Duration(seconds: 9));

    final r = store.syncScan(root, [
      draft('B', [('1.mp3', 11, 100)]),
    ]);
    expect(r.missing, 1);
    expect(store.books().map((b) => b.title), ['B']);
    expect(store.books(includeMissing: true), hasLength(2));

    store.syncScan(root, [
      draft('A', [('1.mp3', 10, 100)]),
      draft('B', [('1.mp3', 11, 100)]),
    ]);
    expect(store.books().firstWhere((b) => b.title == 'A').id, a);
    expect(store.progress(a)!.positionInFile, const Duration(seconds: 9));
  });

  test('scanning one root does not hide books from another root', () {
    store.syncScan(root, [
      draft('A', [('1.mp3', 10, 100)]),
    ]);
    final other = draft('X', [('x.mp3', 99, 100)])
      ..path = '/sdcard/Other/X'
      ..files = [BookFile('/sdcard/Other/X/x.mp3', 99, const Duration(seconds: 100))];
    store.syncScan('/sdcard/Other', [other]);
    expect(store.books(), hasLength(2));
  });

  group('position history', () {
    late int id;
    setUp(() {
      store.syncScan(root, [
        draft('A', [('1.mp3', 10, 100000)]),
      ]);
      id = store.books().single.id;
    });

    Duration s(int x) => Duration(seconds: x);

    test('records saves that have a reason, newest first', () {
      store.saveProgress(id, fileIndex: 0, positionInFile: s(100), reason: SaveReason.pause);
      store.saveProgress(id, fileIndex: 0, positionInFile: s(150)); // periodic: not in history
      store.saveProgress(id, fileIndex: 0, positionInFile: s(900), reason: SaveReason.seek);
      expect(store.history(id).map((h) => (h.positionInFile.inSeconds, h.reason)), [
        (900, SaveReason.seek),
        (100, SaveReason.pause),
      ]);
    });

    test('merges entries a few seconds apart', () {
      store.saveProgress(id, fileIndex: 0, positionInFile: s(100), reason: SaveReason.pause);
      store.saveProgress(id, fileIndex: 0, positionInFile: s(102), reason: SaveReason.pause);
      expect(store.history(id), hasLength(1));
      expect(store.history(id).single.positionInFile, s(102));
    });

    test('keeps the last 50 entries', () {
      for (var i = 0; i < 60; i++) {
        store.saveProgress(id, fileIndex: 0, positionInFile: s(i * 100), reason: SaveReason.pause);
      }
      final h = store.history(id);
      expect(h, hasLength(50));
      expect(h.first.positionInFile, s(5900));
      expect(h.last.positionInFile, s(1000));
    });
  });

  test('reset clears the position but leaves a history entry to undo it', () {
    store.syncScan(root, [
      draft('A', [('1.mp3', 10, 1000)]),
    ]);
    final id = store.books().single.id;
    store.saveProgress(id, fileIndex: 0, positionInFile: const Duration(seconds: 500));
    store.resetProgress(id);
    expect(store.progress(id), isNull);
    expect(store.history(id).first.positionInFile, const Duration(seconds: 500));
  });

  test('mark finished and unfinished', () {
    store.syncScan(root, [
      draft('A', [('1.mp3', 10, 1000)]),
    ]);
    final id = store.books().single.id;
    store.setFinished(id, true);
    expect(store.books().single.finishedAt, isNotNull);
    store.setFinished(id, false);
    expect(store.books().single.finishedAt, isNull);
  });

  test('progress survives closing and reopening the database file', () {
    final dir = Directory.systemTemp.createTempSync('swiftbook_test');
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = '${dir.path}/library.db';
    var s1 = LibraryStore.open(path);
    s1.syncScan(root, [
      draft('A', [('1.mp3', 10, 40000)]),
    ]);
    final id = s1.books().single.id;
    s1.saveProgress(id, fileIndex: 0, positionInFile: const Duration(hours: 10, minutes: 3));
    s1.close();

    s1 = LibraryStore.open(path);
    expect(s1.progress(id)!.positionInFile, const Duration(hours: 10, minutes: 3));
    s1.close();
  });

  test('last played order puts the most recent book first', () {
    store.syncScan(root, [
      draft('A', [('1.mp3', 10, 100)]),
      draft('B', [('1.mp3', 11, 100)]),
    ]);
    final ids = {for (final b in store.books()) b.title: b.id};
    store.saveProgress(ids['A']!, fileIndex: 0, positionInFile: Duration.zero, at: DateTime(2026, 1, 1));
    store.saveProgress(ids['B']!, fileIndex: 0, positionInFile: Duration.zero, at: DateTime(2026, 1, 2));
    expect(store.recentlyPlayed().map((b) => b.title), ['B', 'A']);
  });
}
