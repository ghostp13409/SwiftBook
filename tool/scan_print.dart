// ignore_for_file: avoid_print
// Prints what SwiftBook finds in a folder: dart run tool/scan_print.dart DIR
import 'package:swiftbook/core/library/scanner.dart';

Future<void> main(List<String> args) async {
  final books = await scanLibrary(args.single);
  for (final b in books) {
    print('${b.title} | author=${b.author} | narrator=${b.narrator} | series=${b.series} #${b.seriesIndex} '
        '| ${b.duration} | files=${b.files.length} | chapters=${b.chapters.length} '
        '| cover=${b.coverPath != null ? 'folder' : (b.embeddedCoverFile != null ? 'embedded' : 'none')}');
    for (final c in b.chapters.take(4)) {
      print('    ${c.start} ${c.title} (file ${c.fileIndex})');
    }
  }
}
