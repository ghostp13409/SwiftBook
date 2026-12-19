import 'dart:io';
import 'dart:isolate';

import '../core/library/library_store.dart';
import '../core/metadata/tag_reader.dart';

/// Finds a book's cover as an image file: the embedded cover (pulled out of
/// the audio file once and kept in the app's cache), else a folder image.
class CoverCache {
  CoverCache(this.dir);

  final String dir;
  final _known = <String, String?>{};
  final _pending = <String, Future<String?>>{};

  /// Cached answer, if any, without doing work (for fast list building).
  String? peek(Book b) => _known[b.fingerprint];
  bool knows(Book b) => _known.containsKey(b.fingerprint);

  Future<String?> coverFile(Book b) {
    final key = b.fingerprint;
    if (_known.containsKey(key)) return Future.value(_known[key]);
    return _pending[key] ??= _find(b).then((v) {
      _known[key] = v;
      _pending.remove(key);
      return v;
    });
  }

  Future<String?> _find(Book b) async {
    final idx = b.embeddedCoverFile;
    if (idx != null && idx < b.files.length) {
      final out = File('$dir/${b.fingerprint}.img');
      if (await out.exists() && await out.length() > 0) return out.path;
      final path = b.files[idx].path;
      try {
        final bytes = await Isolate.run(() async => (await readTagsFromFile(path)).cover);
        if (bytes != null && bytes.isNotEmpty) {
          await out.parent.create(recursive: true);
          await out.writeAsBytes(bytes, flush: true);
          return out.path;
        }
      } catch (_) {
        // fall through to a folder image
      }
    }
    final folder = b.coverPath;
    if (folder != null && await File(folder).exists()) return folder;
    return null;
  }

  /// Forget answers, e.g. after a rescan changed covers.
  void clear() => _known.clear();
}
