import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../settings.dart';
import 'book_detector.dart';

/// Why a position was saved. Saves with a reason go into the book's
/// "Where was I?" history; periodic saves (no reason) only move the position.
enum SaveReason { pause, seek, chapter, sleep, close, jump, reset }

class SyncResult {
  int added = 0;
  int updated = 0;
  int missing = 0;
}

/// Details the listener typed in. Null fields keep what the tags say.
class BookEdits {
  const BookEdits({this.title, this.author, this.narrator, this.series, this.seriesIndex, this.coverPath});

  final String? title;
  final String? author;
  final String? narrator;
  final String? series;
  final String? seriesIndex;
  final String? coverPath;

  bool get isEmpty =>
      [title, author, narrator, series, seriesIndex, coverPath].every((v) => v == null || v.trim().isEmpty);

  Map<String, String> toJson() => {
    'title': ?title,
    'author': ?author,
    'narrator': ?narrator,
    'series': ?series,
    'seriesIndex': ?seriesIndex,
    'coverPath': ?coverPath,
  };

  factory BookEdits.fromJson(Map<String, dynamic> m) {
    String? g(String k) => m[k] is String ? m[k] as String : null;
    return BookEdits(
      title: g('title'),
      author: g('author'),
      narrator: g('narrator'),
      series: g('series'),
      seriesIndex: g('seriesIndex'),
      coverPath: g('coverPath'),
    );
  }
}

class Bookmark {
  Bookmark(this.id, this.fileIndex, this.positionInFile, this.position, this.note, this.createdAt);
  final int id;
  final int fileIndex;
  final Duration positionInFile;
  final Duration position;
  final String note;
  final DateTime createdAt;
}

class RestoreResult {
  int matched = 0;
  int pending = 0;
}

class Book {
  int id = 0;
  String fingerprint = '';
  String root = '';
  String path = '';
  String title = '';
  String? author;
  String? narrator;
  String? series;
  String? seriesIndex;
  String? description;
  String? year;
  Duration duration = Duration.zero;
  String? coverPath;
  int? embeddedCoverFile;
  DateTime addedAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime? finishedAt;
  DateTime? lastPlayedAt;
  bool missing = false;
  bool hidden = false;

  /// What the tags or folder said, before the listener's edits.
  String scannedTitle = '';
  String? scannedAuthor;
  String? scannedNarrator;
  String? scannedSeries;
  String? scannedSeriesIndex;
  String? scannedCoverPath;
  BookEdits edits = const BookEdits();
  List<BookFile> files = [];
  List<BookChapter> chapters = [];
}

class Progress {
  Progress(this.fileIndex, this.positionInFile, this.position, this.updatedAt);
  final int fileIndex;
  final Duration positionInFile;

  /// Position within the whole book.
  final Duration position;
  final DateTime updatedAt;
}

class HistoryEntry {
  HistoryEntry(this.fileIndex, this.positionInFile, this.position, this.reason, this.at);
  final int fileIndex;
  final Duration positionInFile;
  final Duration position;
  final SaveReason reason;
  final DateTime at;
}

const _historyLimit = 50;
const _mergeWindow = Duration(seconds: 5);

/// A second bookmark this close to an existing one is the same bookmark.
const _sameBookmark = Duration(seconds: 2);
const _schemaVersion = 2;

/// The library and listening progress, in one SQLite file.
///
/// Built so progress is never lost: every save is its own committed
/// transaction in WAL mode with full sync, rescans never delete or reset
/// progress, books are matched by their files (fingerprint) or folder, and
/// each book keeps its last 50 meaningful positions.
class LibraryStore {
  LibraryStore.inMemory() : _db = sqlite3.openInMemory() {
    _init();
  }

  LibraryStore.open(String path) : _db = sqlite3.open(path) {
    _init();
  }

  final Database _db;

  void close() => _db.close();

  void _init() {
    _db.execute('PRAGMA journal_mode = WAL');
    _db.execute('PRAGMA synchronous = FULL');
    _db.execute('PRAGMA foreign_keys = ON');
    final version = _db.select('PRAGMA user_version').first.values.first as int;
    if (version < 1) {
      _db.execute('''
        CREATE TABLE IF NOT EXISTS books (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          fingerprint TEXT NOT NULL,
          root TEXT NOT NULL,
          path TEXT NOT NULL,
          title TEXT NOT NULL,
          author TEXT, narrator TEXT, series TEXT, series_index TEXT, description TEXT, year TEXT,
          duration_ms INTEGER NOT NULL DEFAULT 0,
          cover_path TEXT,
          embedded_cover_file INTEGER,
          added_at INTEGER NOT NULL,
          finished_at INTEGER,
          last_played_at INTEGER,
          missing INTEGER NOT NULL DEFAULT 0
        );
        CREATE INDEX IF NOT EXISTS books_fingerprint ON books(fingerprint);
        CREATE INDEX IF NOT EXISTS books_path ON books(path);
        CREATE TABLE IF NOT EXISTS book_files (
          book_id INTEGER NOT NULL REFERENCES books(id) ON DELETE CASCADE,
          idx INTEGER NOT NULL,
          path TEXT NOT NULL,
          size INTEGER NOT NULL,
          duration_ms INTEGER NOT NULL,
          PRIMARY KEY (book_id, idx)
        );
        CREATE TABLE IF NOT EXISTS chapters (
          book_id INTEGER NOT NULL REFERENCES books(id) ON DELETE CASCADE,
          idx INTEGER NOT NULL,
          title TEXT NOT NULL,
          start_ms INTEGER NOT NULL,
          file_index INTEGER NOT NULL,
          start_in_file_ms INTEGER NOT NULL,
          PRIMARY KEY (book_id, idx)
        );
        CREATE TABLE IF NOT EXISTS progress (
          book_id INTEGER PRIMARY KEY REFERENCES books(id) ON DELETE CASCADE,
          file_key TEXT NOT NULL,
          file_index INTEGER NOT NULL,
          position_in_file_ms INTEGER NOT NULL,
          position_ms INTEGER NOT NULL,
          updated_at INTEGER NOT NULL
        );
        CREATE TABLE IF NOT EXISTS history (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          book_id INTEGER NOT NULL REFERENCES books(id) ON DELETE CASCADE,
          file_key TEXT NOT NULL,
          file_index INTEGER NOT NULL,
          position_in_file_ms INTEGER NOT NULL,
          position_ms INTEGER NOT NULL,
          reason TEXT NOT NULL,
          at INTEGER NOT NULL
        );
        CREATE INDEX IF NOT EXISTS history_book ON history(book_id, at);
        CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT);
      ''');
    }
    if (version < 2) {
      _tx(() {
        for (final c in [
          'hidden INTEGER NOT NULL DEFAULT 0',
          'edit_title TEXT',
          'edit_author TEXT',
          'edit_narrator TEXT',
          'edit_series TEXT',
          'edit_series_index TEXT',
          'edit_cover_path TEXT',
        ]) {
          _db.execute('ALTER TABLE books ADD COLUMN $c');
        }
        _db.execute('''
          CREATE TABLE IF NOT EXISTS bookmarks (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            book_id INTEGER NOT NULL REFERENCES books(id) ON DELETE CASCADE,
            file_key TEXT NOT NULL,
            file_index INTEGER NOT NULL,
            position_in_file_ms INTEGER NOT NULL,
            position_ms INTEGER NOT NULL,
            note TEXT NOT NULL DEFAULT '',
            created_at INTEGER NOT NULL
          )''');
        _db.execute('CREATE INDEX IF NOT EXISTS bookmarks_book ON bookmarks(book_id)');
        _db.execute('''
          CREATE TABLE IF NOT EXISTS pending_restore (
            fingerprint TEXT NOT NULL,
            path TEXT NOT NULL,
            data TEXT NOT NULL,
            PRIMARY KEY (fingerprint, path)
          )''');
      });
    }
    _db.execute('PRAGMA user_version = $_schemaVersion');
  }

  T _tx<T>(T Function() body) {
    _db.execute('BEGIN IMMEDIATE');
    try {
      final r = body();
      _db.execute('COMMIT');
      return r;
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  // ---------------------------------------------------------------- scan

  /// Brings the library in line with a scan of [root]. Books not found any
  /// more are marked missing, never deleted, so their progress stays.
  SyncResult syncScan(String root, List<BookDraft> drafts, {DateTime? now}) {
    final at = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final result = SyncResult();
    _tx(() {
      final seen = <int>{};
      for (final d in drafts) {
        final id = _match(d, seen);
        if (id == null) {
          _db.execute(
            'INSERT INTO books (fingerprint, root, path, title, author, narrator, series, series_index, '
            'description, year, duration_ms, cover_path, embedded_cover_file, added_at) '
            'VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?)',
            [
              d.fingerprint,
              root,
              d.path,
              d.title,
              d.author,
              d.narrator,
              d.series,
              d.seriesIndex,
              d.description,
              d.year,
              d.duration.inMilliseconds,
              d.coverPath,
              d.embeddedCoverFile,
              at,
            ],
          );
          final newId = _db.lastInsertRowId;
          _writeFilesAndChapters(newId, d);
          seen.add(newId);
          result.added++;
        } else {
          _db.execute(
            'UPDATE books SET fingerprint=?, root=?, path=?, title=?, author=?, narrator=?, series=?, '
            'series_index=?, description=?, year=?, duration_ms=?, cover_path=?, embedded_cover_file=?, '
            'missing=0 WHERE id=?',
            [
              d.fingerprint,
              root,
              d.path,
              d.title,
              d.author,
              d.narrator,
              d.series,
              d.seriesIndex,
              d.description,
              d.year,
              d.duration.inMilliseconds,
              d.coverPath,
              d.embeddedCoverFile,
              id,
            ],
          );
          _writeFilesAndChapters(id, d);
          seen.add(id);
          result.updated++;
        }
      }
      final gone = _db
          .select('SELECT id FROM books WHERE root = ? AND missing = 0', [root])
          .map((r) => r['id'] as int)
          .where((id) => !seen.contains(id))
          .toList();
      for (final id in gone) {
        _db.execute('UPDATE books SET missing = 1 WHERE id = ?', [id]);
      }
      result.missing = gone.length;
      _applyPending();
    });
    return result;
  }

  int? _match(BookDraft d, Set<int> seen) {
    for (final sql in ['SELECT id FROM books WHERE fingerprint = ?', 'SELECT id FROM books WHERE path = ?']) {
      final key = sql.contains('fingerprint') ? d.fingerprint : d.path;
      for (final r in _db.select('$sql ORDER BY missing, id', [key])) {
        final id = r['id'] as int;
        if (!seen.contains(id)) return id;
      }
    }
    return null;
  }

  void _writeFilesAndChapters(int id, BookDraft d) {
    _db.execute('DELETE FROM book_files WHERE book_id = ?', [id]);
    _db.execute('DELETE FROM chapters WHERE book_id = ?', [id]);
    final fs = _db.prepare('INSERT INTO book_files (book_id, idx, path, size, duration_ms) VALUES (?,?,?,?,?)');
    for (var i = 0; i < d.files.length; i++) {
      final f = d.files[i];
      fs.execute([id, i, f.path, f.size, f.duration.inMilliseconds]);
    }
    fs.close();
    final cs = _db.prepare(
      'INSERT INTO chapters (book_id, idx, title, start_ms, file_index, start_in_file_ms) VALUES (?,?,?,?,?,?)',
    );
    for (var i = 0; i < d.chapters.length; i++) {
      final c = d.chapters[i];
      cs.execute([id, i, c.title, c.start.inMilliseconds, c.fileIndex, c.startInFile.inMilliseconds]);
    }
    cs.close();
  }

  // ---------------------------------------------------------------- books

  List<Book> books({bool includeMissing = false, bool includeHidden = false}) {
    final where = [if (!includeMissing) 'missing = 0', if (!includeHidden) 'hidden = 0'];
    return _books(
      where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}',
      'ORDER BY COALESCE(edit_title, title) COLLATE NOCASE, id',
    );
  }

  List<Book> hiddenBooks() => _books('WHERE hidden = 1', 'ORDER BY COALESCE(edit_title, title) COLLATE NOCASE, id');

  /// Books that have been played, most recent first.
  List<Book> recentlyPlayed() => _books(
    'WHERE missing = 0 AND hidden = 0 AND last_played_at IS NOT NULL',
    'ORDER BY last_played_at DESC, id DESC',
  );

  Book? book(int id) => _books('WHERE id = $id', '').firstOrNull;

  List<Book> _books(String where, String order) {
    final rows = _db.select('SELECT * FROM books $where $order');
    return [for (final r in rows) _bookFrom(r)];
  }

  Book _bookFrom(Row r) {
    String? edit(String c) {
      final v = r[c] as String?;
      return v == null || v.trim().isEmpty ? null : v;
    }

    final edits = BookEdits(
      title: edit('edit_title'),
      author: edit('edit_author'),
      narrator: edit('edit_narrator'),
      series: edit('edit_series'),
      seriesIndex: edit('edit_series_index'),
      coverPath: edit('edit_cover_path'),
    );
    final b = Book()
      ..id = r['id'] as int
      ..fingerprint = r['fingerprint'] as String
      ..root = r['root'] as String
      ..path = r['path'] as String
      ..title = r['title'] as String
      ..author = r['author'] as String?
      ..narrator = r['narrator'] as String?
      ..series = r['series'] as String?
      ..seriesIndex = r['series_index'] as String?
      ..description = r['description'] as String?
      ..year = r['year'] as String?
      ..duration = Duration(milliseconds: r['duration_ms'] as int)
      ..coverPath = r['cover_path'] as String?
      ..embeddedCoverFile = r['embedded_cover_file'] as int?
      ..addedAt = DateTime.fromMillisecondsSinceEpoch(r['added_at'] as int)
      ..finishedAt = _date(r['finished_at'])
      ..lastPlayedAt = _date(r['last_played_at'])
      ..missing = (r['missing'] as int) != 0
      ..hidden = (r['hidden'] as int) != 0
      ..edits = edits;
    b
      ..scannedTitle = b.title
      ..scannedAuthor = b.author
      ..scannedNarrator = b.narrator
      ..scannedSeries = b.series
      ..scannedSeriesIndex = b.seriesIndex
      ..scannedCoverPath = b.coverPath
      ..title = edits.title ?? b.title
      ..author = edits.author ?? b.author
      ..narrator = edits.narrator ?? b.narrator
      ..series = edits.series ?? b.series
      ..seriesIndex = edits.seriesIndex ?? b.seriesIndex
      ..coverPath = edits.coverPath ?? b.coverPath;
    b.files = [
      for (final f in _db.select('SELECT * FROM book_files WHERE book_id = ? ORDER BY idx', [b.id]))
        BookFile(f['path'] as String, f['size'] as int, Duration(milliseconds: f['duration_ms'] as int)),
    ];
    b.chapters = [
      for (final c in _db.select('SELECT * FROM chapters WHERE book_id = ? ORDER BY idx', [b.id]))
        BookChapter(
          title: c['title'] as String,
          start: Duration(milliseconds: c['start_ms'] as int),
          fileIndex: c['file_index'] as int,
          startInFile: Duration(milliseconds: c['start_in_file_ms'] as int),
        ),
    ];
    return b;
  }

  void setFinished(int bookId, bool finished, {DateTime? at}) {
    _db.execute('UPDATE books SET finished_at = ? WHERE id = ?', [
      finished ? (at ?? DateTime.now()).millisecondsSinceEpoch : null,
      bookId,
    ]);
  }

  /// Hidden books leave the library but keep everything; rescans keep them hidden.
  void setHidden(int bookId, bool hidden) {
    _db.execute('UPDATE books SET hidden = ? WHERE id = ?', [hidden ? 1 : 0, bookId]);
  }

  /// Replaces the listener's edits. Empty fields fall back to the tags.
  void editBook(int bookId, BookEdits e) {
    String? v(String? s) => s == null || s.trim().isEmpty ? null : s.trim();
    _db.execute(
      'UPDATE books SET edit_title=?, edit_author=?, edit_narrator=?, edit_series=?, edit_series_index=?, '
      'edit_cover_path=? WHERE id=?',
      [v(e.title), v(e.author), v(e.narrator), v(e.series), v(e.seriesIndex), v(e.coverPath), bookId],
    );
  }

  // ------------------------------------------------------------ bookmarks

  int addBookmark(
    int bookId, {
    required int fileIndex,
    required Duration positionInFile,
    String note = '',
    DateTime? at,
  }) {
    final b = book(bookId);
    if (b == null || b.files.isEmpty) return -1;
    final idx = fileIndex.clamp(0, b.files.length - 1);
    final key = _fileKey(b, idx);
    final near = _db.select(
      'SELECT id FROM bookmarks WHERE book_id = ? AND file_key = ? AND ABS(position_in_file_ms - ?) <= ? LIMIT 1',
      [bookId, key, positionInFile.inMilliseconds, _sameBookmark.inMilliseconds],
    ).firstOrNull;
    if (near != null) return near['id'] as int;
    _db.execute(
      'INSERT INTO bookmarks (book_id, file_key, file_index, position_in_file_ms, position_ms, note, created_at) '
      'VALUES (?,?,?,?,?,?,?)',
      [
        bookId,
        key,
        idx,
        positionInFile.inMilliseconds,
        _bookPosition(b, idx, positionInFile).inMilliseconds,
        note,
        (at ?? DateTime.now()).millisecondsSinceEpoch,
      ],
    );
    return _db.lastInsertRowId;
  }

  /// In book order.
  List<Bookmark> bookmarks(int bookId) {
    final b = book(bookId);
    if (b == null) return [];
    final out = [
      for (final r in _db.select('SELECT * FROM bookmarks WHERE book_id = ?', [bookId]))
        () {
          final (idx, inFile) = _resolve(
            b,
            r['file_key'] as String,
            r['file_index'] as int,
            Duration(milliseconds: r['position_in_file_ms'] as int),
            Duration(milliseconds: r['position_ms'] as int),
          );
          return Bookmark(
            r['id'] as int,
            idx,
            inFile,
            _bookPosition(b, idx, inFile),
            r['note'] as String,
            DateTime.fromMillisecondsSinceEpoch(r['created_at'] as int),
          );
        }(),
    ]..sort((a, c) => a.position.compareTo(c.position));
    return out;
  }

  void updateBookmarkNote(int id, String note) => _db.execute('UPDATE bookmarks SET note = ? WHERE id = ?', [note, id]);

  void deleteBookmark(int id) => _db.execute('DELETE FROM bookmarks WHERE id = ?', [id]);

  // ------------------------------------------------------------- progress

  /// Saves the position. Commits before returning.
  void saveProgress(
    int bookId, {
    required int fileIndex,
    required Duration positionInFile,
    SaveReason? reason,
    DateTime? at,
  }) {
    final b = book(bookId);
    if (b == null || b.files.isEmpty) return;
    final idx = fileIndex.clamp(0, b.files.length - 1);
    final when = (at ?? DateTime.now()).millisecondsSinceEpoch;
    final key = _fileKey(b, idx);
    final pos = _bookPosition(b, idx, positionInFile).inMilliseconds;
    _tx(() {
      _db.execute(
        'INSERT INTO progress (book_id, file_key, file_index, position_in_file_ms, position_ms, updated_at) '
        'VALUES (?,?,?,?,?,?) ON CONFLICT(book_id) DO UPDATE SET file_key=excluded.file_key, '
        'file_index=excluded.file_index, position_in_file_ms=excluded.position_in_file_ms, '
        'position_ms=excluded.position_ms, updated_at=excluded.updated_at',
        [bookId, key, idx, positionInFile.inMilliseconds, pos, when],
      );
      _db.execute('UPDATE books SET last_played_at = ? WHERE id = ?', [when, bookId]);
      if (reason != null) _addHistory(bookId, key, idx, positionInFile.inMilliseconds, pos, reason, when);
    });
  }

  void _addHistory(int bookId, String key, int idx, int posInFile, int pos, SaveReason reason, int at) {
    final last = _db.select(
      'SELECT id, file_index, position_in_file_ms FROM history WHERE book_id = ? ORDER BY at DESC, id DESC LIMIT 1',
      [bookId],
    ).firstOrNull;
    if (last != null &&
        last['file_index'] == idx &&
        ((last['position_in_file_ms'] as int) - posInFile).abs() <= _mergeWindow.inMilliseconds) {
      _db.execute('UPDATE history SET file_key=?, position_in_file_ms=?, position_ms=?, reason=?, at=? WHERE id=?', [
        key,
        posInFile,
        pos,
        reason.name,
        at,
        last['id'],
      ]);
    } else {
      _db.execute(
        'INSERT INTO history (book_id, file_key, file_index, position_in_file_ms, position_ms, reason, at) '
        'VALUES (?,?,?,?,?,?,?)',
        [bookId, key, idx, posInFile, pos, reason.name, at],
      );
    }
    _db.execute(
      'DELETE FROM history WHERE book_id = ? AND id NOT IN '
      '(SELECT id FROM history WHERE book_id = ? ORDER BY at DESC, id DESC LIMIT $_historyLimit)',
      [bookId, bookId],
    );
  }

  /// The saved position, matched to the book's current files by file name,
  /// so adding or reordering files does not move the listener's place.
  Progress? progress(int bookId) {
    final r = _db.select('SELECT * FROM progress WHERE book_id = ?', [bookId]).firstOrNull;
    if (r == null) return null;
    final b = book(bookId);
    if (b == null || b.files.isEmpty) return null;
    final resolved = _resolve(
      b,
      r['file_key'] as String,
      r['file_index'] as int,
      Duration(milliseconds: r['position_in_file_ms'] as int),
      Duration(milliseconds: r['position_ms'] as int),
    );
    return Progress(
      resolved.$1,
      resolved.$2,
      _bookPosition(b, resolved.$1, resolved.$2),
      DateTime.fromMillisecondsSinceEpoch(r['updated_at'] as int),
    );
  }

  /// Newest first.
  List<HistoryEntry> history(int bookId) {
    final b = book(bookId);
    if (b == null) return [];
    return [
      for (final r in _db.select('SELECT * FROM history WHERE book_id = ? ORDER BY at DESC, id DESC', [bookId]))
        () {
          final (idx, inFile) = _resolve(
            b,
            r['file_key'] as String,
            r['file_index'] as int,
            Duration(milliseconds: r['position_in_file_ms'] as int),
            Duration(milliseconds: r['position_ms'] as int),
          );
          return HistoryEntry(
            idx,
            inFile,
            _bookPosition(b, idx, inFile),
            SaveReason.values.byName(r['reason'] as String),
            DateTime.fromMillisecondsSinceEpoch(r['at'] as int),
          );
        }(),
    ];
  }

  /// Forgets the position (e.g. to listen again), keeping it in history.
  void resetProgress(int bookId, {DateTime? at}) {
    final r = _db.select('SELECT * FROM progress WHERE book_id = ?', [bookId]).firstOrNull;
    _tx(() {
      if (r != null) {
        _db.execute(
          'INSERT INTO history (book_id, file_key, file_index, position_in_file_ms, position_ms, reason, at) '
          'VALUES (?,?,?,?,?,?,?)',
          [
            bookId,
            r['file_key'],
            r['file_index'],
            r['position_in_file_ms'],
            r['position_ms'],
            SaveReason.reset.name,
            (at ?? DateTime.now()).millisecondsSinceEpoch,
          ],
        );
      }
      _db.execute('DELETE FROM progress WHERE book_id = ?', [bookId]);
    });
  }

  // ------------------------------------------------------------- settings

  Settings loadSettings() {
    final r = _db.select("SELECT value FROM meta WHERE key = 'settings'").firstOrNull;
    return Settings.fromJson(r?['value'] as String?);
  }

  void saveSettings(Settings s) {
    _db.execute(
      "INSERT INTO meta (key, value) VALUES ('settings', ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value",
      [s.toJson()],
    );
  }

  // --------------------------------------------------------------- backup

  /// Everything the listener made: positions, history, bookmarks, finished
  /// and hidden marks, edits and settings. Books are named by their files
  /// (fingerprint) and folder, so a backup fits a fresh install.
  String exportBackup({DateTime? at}) {
    final books = <Map<String, Object?>>[];
    for (final r in _db.select('SELECT * FROM books ORDER BY id')) {
      final id = r['id'] as int;
      final progress = _db.select('SELECT * FROM progress WHERE book_id = ?', [id]).firstOrNull;
      final history = _db.select('SELECT * FROM history WHERE book_id = ? ORDER BY at, id', [id]);
      final marks = _db.select('SELECT * FROM bookmarks WHERE book_id = ? ORDER BY id', [id]);
      final edits = BookEdits(
        title: r['edit_title'] as String?,
        author: r['edit_author'] as String?,
        narrator: r['edit_narrator'] as String?,
        series: r['edit_series'] as String?,
        seriesIndex: r['edit_series_index'] as String?,
        coverPath: r['edit_cover_path'] as String?,
      );
      final hidden = (r['hidden'] as int) != 0;
      if (progress == null &&
          history.isEmpty &&
          marks.isEmpty &&
          r['finished_at'] == null &&
          !hidden &&
          edits.isEmpty) {
        continue;
      }
      books.add({
        'fingerprint': r['fingerprint'],
        'path': r['path'],
        'title': r['title'],
        'finishedAt': r['finished_at'],
        'lastPlayedAt': r['last_played_at'],
        'hidden': hidden,
        'edits': edits.toJson(),
        if (progress != null)
          'progress': {
            'fileKey': progress['file_key'],
            'fileIndex': progress['file_index'],
            'positionInFileMs': progress['position_in_file_ms'],
            'positionMs': progress['position_ms'],
            'updatedAt': progress['updated_at'],
          },
        'history': [
          for (final h in history)
            {
              'fileKey': h['file_key'],
              'fileIndex': h['file_index'],
              'positionInFileMs': h['position_in_file_ms'],
              'positionMs': h['position_ms'],
              'reason': h['reason'],
              'at': h['at'],
            },
        ],
        'bookmarks': [
          for (final m in marks)
            {
              'fileKey': m['file_key'],
              'fileIndex': m['file_index'],
              'positionInFileMs': m['position_in_file_ms'],
              'positionMs': m['position_ms'],
              'note': m['note'],
              'createdAt': m['created_at'],
            },
        ],
      });
    }
    final settings = _db.select("SELECT value FROM meta WHERE key = 'settings'").firstOrNull?['value'] as String?;
    return const JsonEncoder.withIndent(' ').convert({
      'app': 'SwiftBook',
      'version': 1,
      'exportedAt': (at ?? DateTime.now()).millisecondsSinceEpoch,
      if (settings != null) 'settings': jsonDecode(settings),
      'books': books,
    });
  }

  /// Merges a backup into the library. Newer progress already here is kept;
  /// books not scanned yet are restored when a later scan finds them.
  /// Throws [FormatException] for anything that is not a SwiftBook backup.
  RestoreResult importBackup(String json) {
    final Object? decoded;
    try {
      decoded = jsonDecode(json);
    } on FormatException {
      throw const FormatException('This file is not a SwiftBook backup.');
    }
    if (decoded is! Map<String, dynamic> ||
        decoded['app'] != 'SwiftBook' ||
        decoded['version'] is! int ||
        (decoded['version'] as int) > 1 ||
        decoded['books'] is! List) {
      throw const FormatException('This file is not a SwiftBook backup.');
    }
    final Map<String, dynamic> data = decoded;
    final result = RestoreResult();
    _tx(() {
      for (final e in (data['books'] as List).whereType<Map<String, dynamic>>()) {
        final fingerprint = e['fingerprint'] is String ? e['fingerprint'] as String : '';
        final path = e['path'] is String ? e['path'] as String : '';
        final id = _findBook(fingerprint, path);
        if (id == null) {
          _db.execute(
            'INSERT INTO pending_restore (fingerprint, path, data) VALUES (?,?,?) '
            'ON CONFLICT(fingerprint, path) DO UPDATE SET data = excluded.data',
            [fingerprint, path, jsonEncode(e)],
          );
          result.pending++;
        } else {
          _applyEntry(id, e);
          result.matched++;
        }
      }
      final settings = data['settings'];
      if (settings is Map<String, dynamic>) {
        _db.execute(
          "INSERT INTO meta (key, value) VALUES ('settings', ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value",
          [Settings.fromJson(jsonEncode(settings)).toJson()],
        );
      }
    });
    return result;
  }

  int? _findBook(String fingerprint, String path) {
    final both = _db.select('SELECT id FROM books WHERE fingerprint = ? AND path = ? ORDER BY missing, id LIMIT 1', [
      fingerprint,
      path,
    ]).firstOrNull;
    if (both != null) return both['id'] as int;
    for (final (col, key) in [('fingerprint', fingerprint), ('path', path)]) {
      if (key.isEmpty) continue;
      final r = _db.select('SELECT id FROM books WHERE $col = ? ORDER BY missing, id LIMIT 1', [key]).firstOrNull;
      if (r != null) return r['id'] as int;
    }
    return null;
  }

  void _applyPending() {
    for (final r in _db.select('SELECT * FROM pending_restore')) {
      final id = _findBook(r['fingerprint'] as String, r['path'] as String);
      if (id == null) continue;
      _applyEntry(id, jsonDecode(r['data'] as String) as Map<String, dynamic>);
      _db.execute('DELETE FROM pending_restore WHERE fingerprint = ? AND path = ?', [r['fingerprint'], r['path']]);
    }
  }

  void _applyEntry(int id, Map<String, dynamic> e) {
    int? n(Object? v) => v is int ? v : null;
    String? t(Object? v) => v is String ? v : null;

    final pr = e['progress'];
    if (pr is Map<String, dynamic> && t(pr['fileKey']) != null && n(pr['updatedAt']) != null) {
      final local = _db.select('SELECT updated_at FROM progress WHERE book_id = ?', [id]).firstOrNull;
      if (local == null || (local['updated_at'] as int) < (pr['updatedAt'] as int)) {
        _db.execute(
          'INSERT INTO progress (book_id, file_key, file_index, position_in_file_ms, position_ms, updated_at) '
          'VALUES (?,?,?,?,?,?) ON CONFLICT(book_id) DO UPDATE SET file_key=excluded.file_key, '
          'file_index=excluded.file_index, position_in_file_ms=excluded.position_in_file_ms, '
          'position_ms=excluded.position_ms, updated_at=excluded.updated_at',
          [
            id,
            pr['fileKey'],
            n(pr['fileIndex']) ?? 0,
            n(pr['positionInFileMs']) ?? 0,
            n(pr['positionMs']) ?? 0,
            pr['updatedAt'],
          ],
        );
      }
    }
    final lastPlayed = n(e['lastPlayedAt']);
    if (lastPlayed != null) {
      _db.execute('UPDATE books SET last_played_at = MAX(COALESCE(last_played_at, 0), ?) WHERE id = ?', [
        lastPlayed,
        id,
      ]);
    }

    for (final h in (e['history'] is List ? e['history'] as List : const []).whereType<Map<String, dynamic>>()) {
      final key = t(h['fileKey']), at = n(h['at']), inFile = n(h['positionInFileMs']);
      final reason = SaveReason.values.where((r) => r.name == h['reason']).firstOrNull;
      if (key == null || at == null || inFile == null || reason == null) continue;
      final exists = _db.select(
        'SELECT 1 FROM history WHERE book_id = ? AND file_key = ? AND position_in_file_ms = ? '
        'AND at = ?',
        [id, key, inFile, at],
      ).isNotEmpty;
      if (!exists) {
        _db.execute(
          'INSERT INTO history (book_id, file_key, file_index, position_in_file_ms, position_ms, reason, at) '
          'VALUES (?,?,?,?,?,?,?)',
          [id, key, n(h['fileIndex']) ?? 0, inFile, n(h['positionMs']) ?? 0, reason.name, at],
        );
      }
    }
    _db.execute(
      'DELETE FROM history WHERE book_id = ? AND id NOT IN '
      '(SELECT id FROM history WHERE book_id = ? ORDER BY at DESC, id DESC LIMIT $_historyLimit)',
      [id, id],
    );

    for (final m in (e['bookmarks'] is List ? e['bookmarks'] as List : const []).whereType<Map<String, dynamic>>()) {
      final key = t(m['fileKey']), created = n(m['createdAt']), inFile = n(m['positionInFileMs']);
      if (key == null || created == null || inFile == null) continue;
      final exists = _db.select(
        'SELECT 1 FROM bookmarks WHERE book_id = ? AND file_key = ? AND '
        'position_in_file_ms = ? AND created_at = ?',
        [id, key, inFile, created],
      ).isNotEmpty;
      if (!exists) {
        _db.execute(
          'INSERT INTO bookmarks (book_id, file_key, file_index, position_in_file_ms, position_ms, note, created_at) '
          'VALUES (?,?,?,?,?,?,?)',
          [id, key, n(m['fileIndex']) ?? 0, inFile, n(m['positionMs']) ?? 0, t(m['note']) ?? '', created],
        );
      }
    }

    final finished = n(e['finishedAt']);
    if (finished != null) {
      _db.execute('UPDATE books SET finished_at = COALESCE(finished_at, ?) WHERE id = ?', [finished, id]);
    }
    if (e['hidden'] == true) _db.execute('UPDATE books SET hidden = 1 WHERE id = ?', [id]);

    final edits = e['edits'] is Map<String, dynamic> ? BookEdits.fromJson(e['edits'] as Map<String, dynamic>) : null;
    if (edits != null && !edits.isEmpty) {
      final current = book(id)!.edits;
      if (current.isEmpty) editBook(id, edits);
    }
  }

  // -------------------------------------------------------------- helpers

  String _fileKey(Book b, int idx) {
    final f = b.files[idx].path;
    return p.posix.isWithin(b.path, f) ? p.posix.relative(f, from: b.path) : p.posix.basename(f);
  }

  (int, Duration) _resolve(Book b, String key, int storedIndex, Duration inFile, Duration bookPos) {
    final keys = [for (var i = 0; i < b.files.length; i++) _fileKey(b, i)];
    var idx = keys.indexOf(key);
    if (idx < 0) {
      final base = p.posix.basename(key);
      final matches = [
        for (var i = 0; i < keys.length; i++)
          if (p.posix.basename(keys[i]) == base) i,
      ];
      if (matches.length == 1) idx = matches.single;
    }
    if (idx >= 0) return (idx, inFile);
    // The file is gone: fall back to the same place in the whole book.
    var rest = bookPos;
    for (var i = 0; i < b.files.length; i++) {
      final d = b.files[i].duration;
      if (rest < d || i == b.files.length - 1) return (i, rest < d ? rest : d);
      rest -= d;
    }
    return (0, Duration.zero);
  }

  Duration _bookPosition(Book b, int idx, Duration inFile) {
    var total = Duration.zero;
    for (var i = 0; i < idx && i < b.files.length; i++) {
      total += b.files[i].duration;
    }
    return total + inFile;
  }

  static DateTime? _date(Object? v) => v == null ? null : DateTime.fromMillisecondsSinceEpoch(v as int);
}
