import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../metadata/audio_tags.dart';
import 'natural_sort.dart';

final _p = p.posix;

/// One audio file found while scanning, with the tags read from it.
class ScannedFile {
  ScannedFile({required this.path, required this.size, required this.tags, this.hasCover = false});
  final String path;
  final int size;
  final AudioTags tags;

  /// The file has an embedded cover. Covers are read again when shown,
  /// so the scan does not keep image bytes in memory.
  final bool hasCover;
}

class BookFile {
  BookFile(this.path, this.size, this.duration);
  final String path;
  final int size;
  final Duration duration;
}

class BookChapter {
  BookChapter({required this.title, required this.start, required this.fileIndex, required this.startInFile});
  final String title;

  /// Start within the whole book.
  final Duration start;
  final int fileIndex;
  final Duration startInFile;
}

/// A book worked out from the files on disk, before it is saved.
class BookDraft {
  /// The book's folder, or its file for a single-file book in a shared folder.
  String path = '';
  String title = '';
  String? author;
  String? narrator;
  String? series;
  String? seriesIndex;
  String? description;
  String? year;
  List<BookFile> files = [];
  List<BookChapter> chapters = [];
  Duration duration = Duration.zero;

  /// Stays the same when the book's folder is moved or renamed, changes
  /// when its files change. Used to keep progress across rescans.
  String fingerprint = '';
  String? coverPath;
  int? embeddedCoverFile;
}

final _discFolder = RegExp(r'^(cd|disc|disk|part|pt|vol|volume)[\s._-]*(\d+)\b', caseSensitive: false);
const _coverNames = ['cover', 'folder', 'front', 'albumart', 'albumartlarge', 'poster'];

/// Groups scanned files into books.
///
/// - A folder of audio files is one book (CD 1 / Disc 2 / Part 3 subfolders
///   are merged into their parent's book).
/// - A folder whose files carry different album tags is split by album.
/// - A folder of files that each have their own chapters and no shared
///   album (e.g. several .m4b books) gives one book per file.
/// - Files lying directly in the root folder are separate books unless
///   their tags say they belong together.
List<BookDraft> detectBooks(String root, List<ScannedFile> files, {Map<String, List<String>> imagesByDir = const {}}) {
  final rootDir = _p.normalize(root);
  final groups = <String, List<_Entry>>{};
  final groupDirs = <String, Set<String>>{};

  for (final file in files) {
    final dir = _p.dirname(file.path);
    var key = dir;
    var disc = 0;
    final m = _discFolder.firstMatch(_p.basename(dir));
    if (m != null && dir != rootDir && _p.isWithin(rootDir, dir)) {
      key = _p.dirname(dir);
      disc = int.parse(m.group(2)!);
    }
    groups.putIfAbsent(key, () => []).add(_Entry(file, disc));
    groupDirs.putIfAbsent(key, () => {}).add(dir);
  }

  final books = <BookDraft>[];
  for (final MapEntry(key: dir, value: entries) in groups.entries) {
    final split = _split(dir, rootDir, entries);
    for (final part in split) {
      final wholeFolder = split.length == 1;
      books.add(_build(rootDir, dir, part, wholeFolder, groupDirs[dir]!, imagesByDir));
    }
  }
  books.sort((a, b) => naturalCompare(a.path, b.path));
  return books;
}

class _Entry {
  _Entry(this.file, this.folderDisc);
  final ScannedFile file;
  final int folderDisc;
  AudioTags get tags => file.tags;
}

List<List<_Entry>> _split(String dir, String root, List<_Entry> entries) {
  if (entries.length == 1) return [entries];

  final albums = {
    for (final e in entries)
      if (_clean(e.tags.album) != null) _clean(e.tags.album)!.toLowerCase(),
  };
  if (albums.length > 1) {
    final byAlbum = <String, List<_Entry>>{};
    final loose = <List<_Entry>>[];
    for (final e in entries) {
      final a = _clean(e.tags.album)?.toLowerCase();
      if (a == null) {
        loose.add([e]);
      } else {
        byAlbum.putIfAbsent(a, () => []).add(e);
      }
    }
    return [...byAlbum.values, ...loose];
  }

  final allHaveChapters = entries.every((e) => e.tags.chapters.length >= 2);
  if (albums.isEmpty && (allHaveChapters || dir == root)) {
    return [
      for (final e in entries) [e],
    ];
  }
  return [entries];
}

BookDraft _build(
  String root,
  String dir,
  List<_Entry> entries,
  bool wholeFolder,
  Set<String> dirs,
  Map<String, List<String>> imagesByDir,
) {
  final ordered = _order(entries, dir);
  final b = BookDraft();
  final single = ordered.length == 1;
  final isFolderBook = wholeFolder && dir != root;
  b.path = isFolderBook ? dir : (single ? ordered.single.file.path : dir);

  final tags = [for (final e in ordered) e.tags];
  final album = _common(tags.map((t) => t.album));
  String? tagTitle;
  String nameSource;
  if (single) {
    final t = ordered.single.tags;
    tagTitle = _clean(t.album) ?? _clean(t.title);
    nameSource = isFolderBook ? _p.basename(dir) : _stem(ordered.single.file.path);
  } else {
    tagTitle = album;
    nameSource = dir == root ? _stem(ordered.first.file.path) : _p.basename(dir);
  }
  final fromName = nameParts(nameSource);
  b.title = tagTitle != null ? _dropUnabridged(tagTitle) : fromName.title;

  b.author = _mostCommon(tags.map((t) => t.albumArtist)) ?? _mostCommon(tags.map((t) => t.artist));
  if (b.author == null && tagTitle == null) b.author = fromName.author;
  if (b.author == null) {
    final parent = isFolderBook ? _p.dirname(dir) : dir;
    if (parent != root && _p.isWithin(root, parent)) b.author = _p.basename(parent);
  }
  b.narrator = _mostCommon(tags.map((t) => t.narrator)) ?? _mostCommon(tags.map((t) => t.composer));
  b.series = _first(tags.map((t) => t.series));
  b.seriesIndex = _first(tags.map((t) => t.seriesIndex));
  b.description = _first(tags.map((t) => t.description));
  b.year = _first(tags.map((t) => t.year));

  b.files = [for (final e in ordered) BookFile(e.file.path, e.file.size, e.tags.duration ?? Duration.zero)];
  b.duration = b.files.fold(Duration.zero, (a, f) => a + f.duration);
  b.chapters = _chapters(ordered, single);

  final coverIndex = ordered.indexWhere((e) => e.file.hasCover);
  b.embeddedCoverFile = coverIndex < 0 ? null : coverIndex;
  b.coverPath = _folderImage([dir, ...dirs], imagesByDir);

  final keys = [for (final e in ordered) '${_p.basename(e.file.path).toLowerCase()}|${e.file.size}']..sort();
  b.fingerprint = sha1.convert(utf8.encode(keys.join('\n'))).toString();
  return b;
}

List<_Entry> _order(List<_Entry> entries, String dir) {
  final list = [...entries];
  final tracks = list.map((e) => (e.folderDisc, e.tags.disc ?? 0, e.tags.track)).toList();
  final allTracked =
      tracks.every((t) => t.$3 != null) && tracks.map((t) => '${t.$1}/${t.$2}/${t.$3}').toSet().length == tracks.length;
  if (allTracked) {
    list.sort((a, b) {
      final c = a.folderDisc.compareTo(b.folderDisc);
      if (c != 0) return c;
      final d = (a.tags.disc ?? 0).compareTo(b.tags.disc ?? 0);
      if (d != 0) return d;
      return a.tags.track!.compareTo(b.tags.track!);
    });
  } else {
    list.sort((a, b) {
      final c = a.folderDisc.compareTo(b.folderDisc);
      if (c != 0) return c;
      return naturalCompare(_p.relative(a.file.path, from: dir), _p.relative(b.file.path, from: dir));
    });
  }
  return list;
}

List<BookChapter> _chapters(List<_Entry> files, bool single) {
  final titles = [for (final e in files) _clean(e.tags.title)];
  final present = titles.whereType<String>().toList();
  final useTitles = present.toSet().length == present.length;

  final stems = [for (final e in files) _stem(e.file.path)];
  final stemsUnique = stems.toSet().length == stems.length;
  String fileLabel(int i) {
    if (stemsUnique) return stems[i];
    final folder = _p.basename(_p.dirname(files[i].file.path));
    return '$folder · ${stems[i]}';
  }

  final out = <BookChapter>[];
  var offset = Duration.zero;
  for (var i = 0; i < files.length; i++) {
    final t = files[i].tags;
    if (t.chapters.length >= 2 || (single && t.chapters.isNotEmpty)) {
      for (final c in t.chapters) {
        out.add(BookChapter(title: c.title, start: offset + c.start, fileIndex: i, startInFile: c.start));
      }
    } else if (!single) {
      final title = (useTitles ? titles[i] : null) ?? fileLabel(i);
      out.add(BookChapter(title: title, start: offset, fileIndex: i, startInFile: Duration.zero));
    }
    offset += t.duration ?? Duration.zero;
  }
  return out;
}

String? _folderImage(Iterable<String> dirs, Map<String, List<String>> imagesByDir) {
  final images = [for (final d in dirs) ...?imagesByDir[d]];
  if (images.isEmpty) return null;
  for (final name in _coverNames) {
    for (final img in images) {
      if (_stem(img).toLowerCase() == name) return img;
    }
  }
  return ([...images]..sort(naturalCompare)).first;
}

String _stem(String path) => _p.basenameWithoutExtension(path);

final _bracketed = RegExp(r'\s*\[[^\]]*\]');
final _unabridged = RegExp(r'\s*[(\[](un)?abridged[)\]]\s*$', caseSensitive: false);
final _yearParens = RegExp(r'\s*\((\d{4})\)\s*$');
final _nameWord = RegExp(r"^(\p{Lu}[\p{L}'’.-]*|\p{Lu}\.)$", unicode: true);

String _dropUnabridged(String s) {
  final t = s.replaceFirst(_unabridged, '').trim();
  return t.isEmpty ? s : t;
}

bool _looksLikePerson(String s) {
  final words = s.split(RegExp(r'\s+'));
  if (words.length < 2 || words.length > 4 || s.length > 40) return false;
  if (const {'The', 'A', 'An'}.contains(words.first)) return false;
  return words.every(_nameWord.hasMatch);
}

/// A title, and an author when it is plain, read from a folder or file name
/// such as "Author - Title [ASIN]" or "Title_ Subtitle (2013)".
({String title, String? author}) nameParts(String name) {
  var n = name.replaceAll(_bracketed, '').replaceFirst(_yearParens, '').replaceAll('_ ', ': ').trim();
  n = _dropUnabridged(n);
  if (n.isEmpty) return (title: name.trim(), author: null);
  final dash = n.indexOf(' - ');
  if (dash > 0) {
    final left = n.substring(0, dash).trim();
    final right = n.substring(dash + 3).trim();
    if (right.isNotEmpty) {
      if (_looksLikePerson(left)) return (title: right, author: left);
      return (title: '$left: $right', author: null);
    }
  }
  return (title: n, author: null);
}

String? _clean(String? s) {
  final t = s?.trim();
  return (t == null || t.isEmpty) ? null : t;
}

String? _first(Iterable<String?> values) => values.map(_clean).whereType<String>().firstOrNull;

/// The value when every file that has one agrees, else null.
String? _common(Iterable<String?> values) {
  final set = values.map(_clean).whereType<String>().toSet();
  return set.length == 1 ? set.single : null;
}

String? _mostCommon(Iterable<String?> values) {
  final counts = <String, int>{};
  for (final v in values.map(_clean).whereType<String>()) {
    counts[v] = (counts[v] ?? 0) + 1;
  }
  if (counts.isEmpty) return null;
  return counts.entries.reduce((a, b) => b.value > a.value ? b : a).key;
}
