final _chunk = RegExp(r'(\d+)|(\D+)');

/// Compares strings so that "Chapter 2" comes before "Chapter 10".
int naturalCompare(String a, String b) {
  final ca = _chunk.allMatches(a.toLowerCase()).toList();
  final cb = _chunk.allMatches(b.toLowerCase()).toList();
  for (var i = 0; i < ca.length && i < cb.length; i++) {
    final x = ca[i], y = cb[i];
    int c;
    if (x.group(1) != null && y.group(1) != null) {
      c = BigInt.parse(x.group(1)!).compareTo(BigInt.parse(y.group(1)!));
      if (c == 0) c = x.group(1)!.length.compareTo(y.group(1)!.length);
    } else {
      c = x.group(0)!.compareTo(y.group(0)!);
    }
    if (c != 0) return c;
  }
  final c = ca.length.compareTo(cb.length);
  return c != 0 ? c : a.compareTo(b);
}
