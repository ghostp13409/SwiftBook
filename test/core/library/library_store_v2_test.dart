import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:swiftbook/core/library/book_detector.dart';
import 'package:swiftbook/core/library/library_store.dart';

import 'library_store_test.dart' show draft, root;

void main() {
  late LibraryStore store;
  final added = <String>[];
  setUp(() {
    store = LibraryStore.inMemory();
    added.clear();
  });
  tearDown(() => store.close());

  // Each test book has its own file sizes, so its own fingerprint.
  BookDraft bookDraft(String name) => draft(name, [('1.mp3', 10 + name.codeUnitAt(0), 100), ('2.mp3', 20, 200)]);
  int addBook([String name = 'A']) {
    added.add(name);
    store.syncScan(root, [for (final n in added) bookDraft(n)]);
    return store.books(includeHidden: true).firstWhere((b) => b.path.endsWith('/$name')).id;
  }

  group('bookmarks', () {
    test('add, list in book order, edit the note, delete', () {
      final id = addBook();
      final late = store.addBookmark(id, fileIndex: 1, positionInFile: const Duration(seconds: 50), note: 'later');
      store.addBookmark(id, fileIndex: 0, positionInFile: const Duration(seconds: 5), note: '');
      expect(store.bookmarks(id).map((b) => b.position.inSeconds), [5, 150]);
      store.updateBookmarkNote(late, 'the twist');
      expect(store.bookmarks(id).last.note, 'the twist');
      store.deleteBookmark(late);
      expect(store.bookmarks(id), hasLength(1));
    });

    test('adding a bookmark at the same spot again gives back the same one', () {
      final id = addBook();
      final a = store.addBookmark(id, fileIndex: 0, positionInFile: const Duration(seconds: 40));
      final b = store.addBookmark(id, fileIndex: 0, positionInFile: const Duration(milliseconds: 41500));
      expect(b, a);
      expect(store.bookmarks(id), hasLength(1));
      store.addBookmark(id, fileIndex: 0, positionInFile: const Duration(seconds: 45));
      expect(store.bookmarks(id), hasLength(2));
    });

    test('a bookmark follows its file when files are added in front', () {
      final id = addBook();
      store.addBookmark(id, fileIndex: 1, positionInFile: const Duration(seconds: 50), note: 'x');
      store.syncScan(root, [
        draft('A', [('0.mp3', 5, 60), ('1.mp3', 10 + 65, 100), ('2.mp3', 20, 200)]),
      ]);
      final b = store.bookmarks(id).single;
      expect(b.fileIndex, 2);
      expect(b.positionInFile, const Duration(seconds: 50));
    });
  });

  group('hide', () {
    test('a hidden book leaves the library and stays hidden after a rescan', () {
      final id = addBook();
      store.setHidden(id, true);
      expect(store.books(), isEmpty);
      expect(store.hiddenBooks().single.id, id);
      store.syncScan(root, [bookDraft('A')]);
      expect(store.books(), isEmpty);
      store.setHidden(id, false);
      expect(store.books().single.id, id);
    });

    test('recently played leaves out hidden books', () {
      final id = addBook();
      store.saveProgress(id, fileIndex: 0, positionInFile: Duration.zero);
      store.setHidden(id, true);
      expect(store.recentlyPlayed(), isEmpty);
    });
  });

  group('edits', () {
    test('your edits win over tags and survive rescans; clearing brings the tags back', () {
      final id = addBook();
      store.editBook(id, const BookEdits(title: 'My Title', author: 'Me', series: 'Saga', seriesIndex: '2'));
      var b = store.book(id)!;
      expect(b.title, 'My Title');
      expect(b.author, 'Me');
      expect(b.series, 'Saga');
      expect(b.seriesIndex, '2');
      expect(b.scannedTitle, 'A');
      store.syncScan(root, [bookDraft('A')]);
      expect(store.book(id)!.title, 'My Title');
      store.editBook(id, const BookEdits());
      b = store.book(id)!;
      expect(b.title, 'A');
      expect(b.author, isNull);
      expect(b.edits.isEmpty, isTrue);
    });

    test('a cover you picked replaces the scanned cover', () {
      final id = addBook();
      store.editBook(id, const BookEdits(coverPath: '/sdcard/Pictures/c.jpg'));
      expect(store.book(id)!.coverPath, '/sdcard/Pictures/c.jpg');
    });
  });

  group('backup', () {
    test('restores progress, history, bookmarks, finished, hidden, edits and settings', () {
      final id = addBook();
      final other = addBook('B');
      store.saveProgress(id, fileIndex: 1, positionInFile: const Duration(seconds: 42), reason: SaveReason.pause);
      store.addBookmark(id, fileIndex: 0, positionInFile: const Duration(seconds: 9), note: 'quote');
      store.setFinished(other, true);
      store.setHidden(other, true);
      store.editBook(id, const BookEdits(title: 'Renamed'));
      final s = store.loadSettings()..skipBack = const Duration(seconds: 10);
      store.saveSettings(s);
      final json = store.exportBackup();

      final fresh = LibraryStore.inMemory();
      fresh.syncScan(root, [bookDraft('A'), bookDraft('B')]);
      final r = fresh.importBackup(json);
      expect(r.matched, 2);
      expect(r.pending, 0);
      final a = fresh.books().single; // B is hidden
      expect(a.title, 'Renamed');
      expect(fresh.progress(a.id)!.position, const Duration(seconds: 142));
      expect(fresh.history(a.id), isNotEmpty);
      expect(fresh.bookmarks(a.id).single.note, 'quote');
      final b = fresh.hiddenBooks().single;
      expect(b.finishedAt, isNotNull);
      expect(fresh.loadSettings().skipBack, const Duration(seconds: 10));
      fresh.close();
    });

    test('newer progress already on the phone is kept', () {
      final id = addBook();
      store.saveProgress(id, fileIndex: 0, positionInFile: const Duration(seconds: 10), at: DateTime(2026, 1, 1));
      final json = store.exportBackup();
      store.saveProgress(id, fileIndex: 1, positionInFile: const Duration(seconds: 80), at: DateTime(2026, 2, 1));
      store.importBackup(json);
      expect(store.progress(id)!.position, const Duration(seconds: 180));
    });

    test('importing twice does not duplicate bookmarks or history', () {
      final id = addBook();
      store.saveProgress(id, fileIndex: 0, positionInFile: const Duration(seconds: 10), reason: SaveReason.pause);
      store.addBookmark(id, fileIndex: 0, positionInFile: const Duration(seconds: 3), note: 'n');
      final json = store.exportBackup();
      store.importBackup(json);
      store.importBackup(json);
      expect(store.bookmarks(id), hasLength(1));
      expect(store.history(id), hasLength(1));
    });

    test('books not scanned yet are restored when they turn up', () {
      final id = addBook();
      store.saveProgress(id, fileIndex: 1, positionInFile: const Duration(seconds: 7));
      final json = store.exportBackup();

      final fresh = LibraryStore.inMemory();
      final r = fresh.importBackup(json);
      expect(r.matched, 0);
      expect(r.pending, 1);
      fresh.syncScan(root, [bookDraft('A')]);
      expect(fresh.progress(fresh.books().single.id)!.position, const Duration(seconds: 107));
      fresh.close();
    });

    test('a broken backup is refused and changes nothing', () {
      final id = addBook();
      store.saveProgress(id, fileIndex: 0, positionInFile: const Duration(seconds: 10));
      expect(() => store.importBackup('{"app":"something else"}'), throwsFormatException);
      expect(() => store.importBackup('not json'), throwsFormatException);
      expect(store.progress(id)!.position, const Duration(seconds: 10));
    });

    test('the backup is plain JSON that names the app and version', () {
      addBook();
      final m = jsonDecode(store.exportBackup()) as Map<String, dynamic>;
      expect(m['app'], 'SwiftBook');
      expect(m['version'], 1);
      expect(m['books'], isA<List>());
    });
  });

  test('a version 1 database is upgraded without losing anything', () {
    final dir = Directory.systemTemp.createTempSync('sb_mig');
    final path = '${dir.path}/library.db';
    var s = LibraryStore.open(path);
    s.syncScan(root, [
      draft('A', [('1.mp3', 10, 100)]),
    ]);
    final id = s.books().single.id;
    s.saveProgress(id, fileIndex: 0, positionInFile: const Duration(seconds: 33));
    s.close();

    // Turn it back into a version 1 file.
    final raw = sqlite3.open(path);
    raw.execute('DROP TABLE bookmarks');
    for (final c in [
      'hidden',
      'edit_title',
      'edit_author',
      'edit_narrator',
      'edit_series',
      'edit_series_index',
      'edit_cover_path',
    ]) {
      raw.execute('ALTER TABLE books DROP COLUMN $c');
    }
    raw.execute('PRAGMA user_version = 1');
    raw.close();

    s = LibraryStore.open(path);
    expect(s.progress(id)!.positionInFile, const Duration(seconds: 33));
    s.addBookmark(id, fileIndex: 0, positionInFile: Duration.zero, note: '');
    s.setHidden(id, true);
    expect(s.hiddenBooks(), hasLength(1));
    s.close();
    dir.deleteSync(recursive: true);
  });
}
