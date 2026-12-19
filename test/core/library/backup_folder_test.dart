import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:swiftbook/core/library/backup_folder.dart';

void main() {
  late Directory dir;
  late BackupFolder folder;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('sb_backup');
    folder = BackupFolder('${dir.path}/SwiftBook/Backups');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  test('writes a dated file, creating the folder', () {
    final f = folder.writeIfDue('{"a":1}', now: DateTime(2026, 12, 19, 13, 5))!;
    expect(f.path.endsWith('swiftbook-backup-2026-12-19-1305.json'), isTrue);
    expect(f.readAsStringSync(), '{"a":1}');
  });

  test('skips when the newest backup is less than a day old', () {
    folder.writeIfDue('1', now: DateTime(2026, 12, 19, 8));
    expect(folder.writeIfDue('2', now: DateTime(2026, 12, 19, 20)), isNull);
    expect(folder.writeIfDue('3', now: DateTime(2026, 12, 20, 9)), isNotNull);
    expect(folder.list(), hasLength(2));
  });

  test('keeps the newest seven', () {
    for (var d = 1; d <= 10; d++) {
      folder.writeIfDue('$d', now: DateTime(2026, 12, d, 9));
    }
    final names = folder.list().map((f) => f.uri.pathSegments.last).toList();
    expect(names, hasLength(7));
    expect(names.first, 'swiftbook-backup-2026-12-10-0900.json'); // newest first
    expect(names.last, 'swiftbook-backup-2026-12-04-0900.json');
  });

  test('writing now ignores the daily limit', () {
    folder.writeIfDue('1', now: DateTime(2026, 12, 19, 8));
    expect(folder.write('2', now: DateTime(2026, 12, 19, 9)), isNotNull);
    expect(folder.list(), hasLength(2));
  });

  test('leaves other files in the folder alone', () {
    Directory(folder.path).createSync(recursive: true);
    File('${folder.path}/notes.txt').writeAsStringSync('mine');
    for (var d = 1; d <= 9; d++) {
      folder.writeIfDue('$d', now: DateTime(2026, 12, d, 9));
    }
    expect(File('${folder.path}/notes.txt').existsSync(), isTrue);
  });
}
