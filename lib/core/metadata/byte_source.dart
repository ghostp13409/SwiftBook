import 'dart:io';
import 'dart:typed_data';

/// Random-access reads from a file or from memory, so tag parsers can
/// jump to the parts they need (MP4 often keeps its tags at the end).
abstract class ByteSource {
  int get length;

  /// Reads up to [count] bytes from [offset]. Returns fewer at the end.
  Future<Uint8List> read(int offset, int count);

  Future<void> close() async {}
}

class MemoryByteSource extends ByteSource {
  MemoryByteSource(this._bytes);
  MemoryByteSource.fromList(List<int> bytes) : _bytes = Uint8List.fromList(bytes);

  final Uint8List _bytes;

  @override
  int get length => _bytes.length;

  @override
  Future<Uint8List> read(int offset, int count) async {
    if (offset >= _bytes.length || count <= 0 || offset < 0) return Uint8List(0);
    final end = (offset + count).clamp(0, _bytes.length);
    return Uint8List.sublistView(_bytes, offset, end);
  }
}

class FileByteSource extends ByteSource {
  FileByteSource._(this._file, this.length);

  final RandomAccessFile _file;

  @override
  final int length;

  static Future<FileByteSource> open(String path) async {
    final f = await File(path).open();
    return FileByteSource._(f, await f.length());
  }

  @override
  Future<Uint8List> read(int offset, int count) async {
    if (offset >= length || count <= 0 || offset < 0) return Uint8List(0);
    await _file.setPosition(offset);
    return _file.read(count.clamp(0, length - offset));
  }

  @override
  Future<void> close() => _file.close();
}
