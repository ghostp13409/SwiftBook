import 'dart:io';

/// A folder of dated backup files: `swiftbook-backup-YYYY-MM-DD-HHMM.json`.
class BackupFolder {
  BackupFolder(this.path);

  final String path;
  static const keep = 7;
  static const every = Duration(days: 1);
  static final _name = RegExp(r'^swiftbook-backup-(\d{4})-(\d{2})-(\d{2})-(\d{2})(\d{2})\.json$');

  /// Backups here, newest first.
  List<File> list() {
    final d = Directory(path);
    if (!d.existsSync()) return [];
    final files = d.listSync().whereType<File>().where((f) => _name.hasMatch(_base(f))).toList()
      ..sort((a, b) => _base(b).compareTo(_base(a)));
    return files;
  }

  /// Writes a backup unless the newest one is less than a day old.
  File? writeIfDue(String json, {DateTime? now}) {
    final at = now ?? DateTime.now();
    final newest = list().firstOrNull;
    if (newest != null) {
      final m = _name.firstMatch(_base(newest))!;
      final when = DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!), int.parse(m[4]!), int.parse(m[5]!));
      if (at.difference(when) < every) return null;
    }
    return write(json, now: at);
  }

  /// Writes a backup now, then keeps only the newest [keep].
  File write(String json, {DateTime? now}) {
    final at = now ?? DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final name = 'swiftbook-backup-${at.year}-${two(at.month)}-${two(at.day)}-${two(at.hour)}${two(at.minute)}.json';
    Directory(path).createSync(recursive: true);
    final f = File('$path/$name');
    // Write beside it first, then rename, so a crash never leaves half a file.
    final tmp = File('$path/.$name.tmp')..writeAsStringSync(json, flush: true);
    tmp.renameSync(f.path);
    for (final old in list().skip(keep)) {
      old.deleteSync();
    }
    return f;
  }

  static String _base(File f) => f.uri.pathSegments.last;
}
