import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;

import '../metadata/tag_reader.dart';
import 'book_detector.dart';

const _imageExtensions = {'jpg', 'jpeg', 'png', 'webp'};
const _batch = 24;

/// Walks [root] (folders inside folders), reads every audio file's tags in
/// background isolates and works out the books. Hidden folders are skipped.
/// [onProgress] gets (files read, files found).
Future<List<BookDraft>> scanLibrary(String root, {void Function(int done, int total)? onProgress}) async {
  final rootDir = Directory(root);
  if (!await rootDir.exists()) return [];
  final normRoot = _norm(rootDir.absolute.path);

  final audio = <(String, int)>[];
  final images = <String, List<String>>{};
  await for (final entity in _walk(rootDir)) {
    final path = _norm(entity.path);
    final ext = p.extension(path).replaceFirst('.', '').toLowerCase();
    if (isAudioPath(path)) {
      audio.add((path, await entity.length()));
    } else if (_imageExtensions.contains(ext)) {
      images.putIfAbsent(p.posix.dirname(path), () => []).add(path);
    }
  }

  final scanned = <ScannedFile>[];
  onProgress?.call(0, audio.length);
  for (var i = 0; i < audio.length; i += _batch) {
    final chunk = audio.sublist(i, (i + _batch).clamp(0, audio.length));
    scanned.addAll(await Isolate.run(() => _readChunk(chunk)));
    onProgress?.call(scanned.length, audio.length);
  }
  return detectBooks(normRoot, scanned, imagesByDir: images);
}

Future<List<ScannedFile>> _readChunk(List<(String, int)> files) async {
  final out = <ScannedFile>[];
  for (final (path, size) in files) {
    final tags = await readTagsFromFile(path);
    final hasCover = tags.cover != null && tags.cover!.isNotEmpty;
    tags.cover = null; // read again when shown; keeps scans light
    out.add(ScannedFile(path: path, size: size, tags: tags, hasCover: hasCover));
  }
  return out;
}

Stream<File> _walk(Directory dir) async* {
  List<FileSystemEntity> entries;
  try {
    entries = await dir.list(followLinks: false).toList();
  } on FileSystemException {
    return; // unreadable folder: skip it
  }
  for (final e in entries) {
    final name = p.basename(e.path);
    if (name.startsWith('.')) continue;
    if (e is File) {
      yield e;
    } else if (e is Directory) {
      yield* _walk(e);
    }
  }
}

/// Library paths always use forward slashes (as on Android).
String _norm(String path) => p.posix.normalize(path.replaceAll(r'\', '/'));
