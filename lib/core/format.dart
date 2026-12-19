/// 1:02:03 or 12:03.
String clock(Duration d) {
  final neg = d.isNegative;
  d = d.abs();
  final h = d.inHours, m = d.inMinutes % 60, s = d.inSeconds % 60;
  final body = h > 0 ? '$h:${_two(m)}:${_two(s)}' : '$m:${_two(s)}';
  return neg ? '-$body' : body;
}

/// 6 h 42 m, 12 m, 40 s.
String words(Duration d) {
  final h = d.inHours, m = d.inMinutes % 60;
  if (h > 0) return m > 0 ? '$h h ${_two(m)} m' : '$h h';
  if (m > 0) return '$m m';
  return '${d.inSeconds} s';
}

String _two(int n) => n.toString().padLeft(2, '0');

/// "today at 13:39", "yesterday at 08:02" or "17 Dec".
String relativeDay(DateTime at, {DateTime? now}) {
  final n = now ?? DateTime.now();
  String two(int v) => v.toString().padLeft(2, '0');
  final day = DateTime(at.year, at.month, at.day);
  final today = DateTime(n.year, n.month, n.day);
  final diff = (today.difference(day).inHours / 24).round(); // 23 or 25 h across a clock change
  final time = '${two(at.hour)}:${two(at.minute)}';
  if (diff == 0) return 'today at $time';
  if (diff == 1) return 'yesterday at $time';
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${at.day} ${months[at.month - 1]}${at.year == n.year ? '' : ' ${at.year}'}';
}
