import 'audio_tags.dart';
import 'byte_source.dart';
import 'flac.dart';
import 'id3.dart';
import 'mp3_duration.dart';
import 'mp4.dart';
import 'ogg.dart';

/// Reads whatever SwiftBook can get from one audio file. The format is
/// worked out from the file's bytes, so a misnamed file still reads.
/// Never throws: unreadable files give empty tags.
Future<AudioTags> readTags(ByteSource src) async {
  try {
    return await _readTags(src);
  } catch (_) {
    return AudioTags();
  }
}

Future<AudioTags> readTagsFromFile(String path) async {
  final src = await FileByteSource.open(path);
  try {
    return await readTags(src);
  } finally {
    await src.close();
  }
}

Future<AudioTags> _readTags(ByteSource src) async {
  final head = await src.read(0, 12);
  if (head.length < 4) return AudioTags();
  final id3Len = id3TagLength(head);
  final afterId3 = id3Len > 0 ? await src.read(id3Len, 4) : head.sublist(0, 4);
  final magic = String.fromCharCodes(afterId3);

  if (magic == 'fLaC') return await readFlac(src) ?? AudioTags();
  if (magic == 'OggS') return await readOgg(src) ?? AudioTags();
  if (head.length >= 8 && String.fromCharCodes(head.sublist(4, 8)) == 'ftyp') {
    return await readMp4(src) ?? AudioTags();
  }

  final tags = await readId3(src) ?? AudioTags();
  tags.duration ??= await mp3Duration(src);
  return tags;
}

/// Audio file extensions SwiftBook looks at while scanning.
const audioExtensions = {
  'mp3',
  'm4a',
  'm4b',
  'mp4',
  'aac',
  'flac',
  'ogg',
  'oga',
  'opus',
  'wav',
  'wma',
  'wv',
  'ape',
  'mka',
  'webm',
};

bool isAudioPath(String path) {
  final dot = path.lastIndexOf('.');
  if (dot < 0 || dot < path.lastIndexOf(RegExp(r'[/\\]'))) return false;
  return audioExtensions.contains(path.substring(dot + 1).toLowerCase());
}
