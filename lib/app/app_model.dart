import 'package:flutter/foundation.dart';

import '../core/library/library_store.dart';
import '../core/library/scanner.dart';
import '../core/playback/playback_controller.dart';
import '../core/settings.dart';
import 'covers.dart';

enum LibraryFilter { all, listening, notStarted, finished }

enum LibrarySort { recent, title, author, added }

/// App-wide state: the library, settings, scanning, and the player.
class AppModel extends ChangeNotifier {
  AppModel({required this.store, required this.controller, required this.covers, required this.settings});

  final LibraryStore store;
  final PlaybackController controller;
  final CoverCache covers;
  Settings settings;

  List<Book> _books = [];
  Map<int, Progress> _progress = {};
  bool scanning = false;
  int scanDone = 0;
  int scanTotal = 0;
  LibraryFilter filter = LibraryFilter.all;
  LibrarySort sort = LibrarySort.recent;
  String query = '';

  List<Book> get allBooks => _books;
  Progress? progressOf(int bookId) => _progress[bookId];

  double fractionOf(Book b) {
    if (b.finishedAt != null) return 1;
    final p = _progress[b.id];
    if (p == null || b.duration == Duration.zero) return 0;
    return (p.position.inMilliseconds / b.duration.inMilliseconds).clamp(0.0, 1.0);
  }

  Duration leftOf(Book b) {
    final p = _progress[b.id]?.position ?? Duration.zero;
    final left = b.duration - p;
    return left.isNegative ? Duration.zero : left;
  }

  /// The book to continue: the most recently played one not finished.
  Book? get continueBook {
    for (final b in store.recentlyPlayed()) {
      if (b.finishedAt == null) return _books.where((x) => x.id == b.id).firstOrNull ?? b;
    }
    return null;
  }

  int count(LibraryFilter f) => _books.where((b) => _matches(b, f)).length;

  List<Book> get visibleBooks {
    final q = query.trim().toLowerCase();
    final list = _books.where((b) => _matches(b, filter)).where((b) {
      if (q.isEmpty) return true;
      return [b.title, b.author, b.narrator, b.series].any((s) => s != null && s.toLowerCase().contains(q));
    }).toList();
    int byTitle(Book a, Book b) => a.title.toLowerCase().compareTo(b.title.toLowerCase());
    switch (sort) {
      case LibrarySort.title:
        list.sort(byTitle);
      case LibrarySort.author:
        list.sort((a, b) {
          final c = (a.author ?? '').toLowerCase().compareTo((b.author ?? '').toLowerCase());
          return c != 0 ? c : byTitle(a, b);
        });
      case LibrarySort.added:
        list.sort((a, b) => b.addedAt.compareTo(a.addedAt));
      case LibrarySort.recent:
        list.sort((a, b) {
          final x = a.lastPlayedAt, y = b.lastPlayedAt;
          if (x == null && y == null) return b.addedAt.compareTo(a.addedAt);
          if (x == null) return 1;
          if (y == null) return -1;
          return y.compareTo(x);
        });
    }
    return list;
  }

  bool _matches(Book b, LibraryFilter f) {
    switch (f) {
      case LibraryFilter.all:
        return true;
      case LibraryFilter.finished:
        return b.finishedAt != null;
      case LibraryFilter.listening:
        return b.finishedAt == null && (_progress[b.id]?.position ?? Duration.zero) > Duration.zero;
      case LibraryFilter.notStarted:
        return b.finishedAt == null && (_progress[b.id]?.position ?? Duration.zero) == Duration.zero;
    }
  }

  void reload() {
    _books = store.books();
    _progress = {for (final b in _books) if (store.progress(b.id) case final p?) b.id: p};
    notifyListeners();
  }

  /// Refreshes one book's progress without reloading the whole library.
  void reloadProgress(int bookId) {
    final p = store.progress(bookId);
    if (p == null) {
      _progress.remove(bookId);
    } else {
      _progress[bookId] = p;
    }
    notifyListeners();
  }

  Future<void> rescan() async {
    if (scanning || settings.roots.isEmpty) return;
    scanning = true;
    scanDone = 0;
    scanTotal = 0;
    notifyListeners();
    try {
      for (final root in settings.roots) {
        final drafts = await scanLibrary(root, onProgress: (done, total) {
          scanDone = done;
          scanTotal = total;
          notifyListeners();
        });
        store.syncScan(root, drafts);
      }
      covers.clear();
      controller.refreshBook();
    } finally {
      scanning = false;
      reload();
    }
  }

  Future<void> addRoot(String path) async {
    if (settings.roots.contains(path)) return;
    updateSettings((s) => s.roots = [...s.roots, path]);
    await rescan();
  }

  void removeRoot(String path) {
    updateSettings((s) => s.roots = s.roots.where((r) => r != path).toList());
    store.syncScan(path, const []); // hides its books; progress is kept
    reload();
  }

  void updateSettings(void Function(Settings s) change) {
    change(settings);
    store.saveSettings(settings);
    notifyListeners();
  }

  void setFilter(LibraryFilter f) {
    filter = f;
    notifyListeners();
  }

  void setSort(LibrarySort s) {
    sort = s;
    notifyListeners();
  }

  void setQuery(String q) {
    query = q;
    notifyListeners();
  }

  void setFinished(Book b, bool finished) {
    store.setFinished(b.id, finished);
    reload();
  }

  void resetProgress(Book b) {
    store.resetProgress(b.id);
    store.setFinished(b.id, false);
    reload();
  }
}
