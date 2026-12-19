import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:swiftbook/core/library/scanner.dart';

import '../../support/id3_builder.dart';
import '../../support/mp4_builder.dart';

void main() {
  late Directory root;

  setUp(() => root = Directory.systemTemp.createTempSync('swiftbook_scan'));
  tearDown(() => root.deleteSync(recursive: true));

  void write(String rel, List<int> bytes) {
    final f = File(p.join(root.path, rel));
    f.parent.createSync(recursive: true);
    f.writeAsBytesSync(bytes);
  }

  test('finds books in nested folders, reads tags, and sees folder covers', () async {
    write('A. Marlowe/The Long Way Home/01.mp3', Id3Builder(version: 4).text('TIT2', 'Opening').build());
    write('A. Marlowe/The Long Way Home/02.mp3', Id3Builder(version: 4).text('TIT2', 'Middle').build());
    write('A. Marlowe/The Long Way Home/cover.jpg', [1, 2, 3]);
    write(
      'Embers.m4b',
      mp4File(moovBody: [...mvhd(timescale: 1000, duration: 5000), ...udtaWithMeta(ilstText('©alb', 'Embers'))]),
    );
    write('notes.txt', [1]);
    write('.hidden/secret.mp3', Id3Builder().build());

    final drafts = await scanLibrary(root.path);
    expect(drafts.map((d) => d.title), unorderedEquals(['The Long Way Home', 'Embers']));

    final lwh = drafts.firstWhere((d) => d.title == 'The Long Way Home');
    expect(lwh.author, 'A. Marlowe');
    expect(lwh.chapters.map((c) => c.title), ['Opening', 'Middle']);
    expect(p.basename(lwh.coverPath!), 'cover.jpg');

    final embers = drafts.firstWhere((d) => d.title == 'Embers');
    expect(embers.duration, const Duration(seconds: 5));
  });

  test('reports progress while it reads files', () async {
    for (var i = 0; i < 5; i++) {
      write('Book/$i.mp3', Id3Builder().build());
    }
    final seen = <int>[];
    await scanLibrary(root.path, onProgress: (done, total) => seen.add(done));
    expect(seen.last, 5);
  });

  test('a missing root gives no books instead of an error', () async {
    expect(await scanLibrary(p.join(root.path, 'nope')), isEmpty);
  });
}
