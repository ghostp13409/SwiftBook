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
