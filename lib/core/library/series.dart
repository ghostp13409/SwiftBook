import 'library_store.dart';
import 'natural_sort.dart';

class SeriesGroup {
  SeriesGroup(this.name, this.books);
  final String name;
  final List<Book> books;
}

/// Books that belong to a series, grouped and in reading order.
List<SeriesGroup> groupBySeries(Iterable<Book> books) {
  final groups = <String, SeriesGroup>{};
  for (final b in books) {
    final name = b.series?.trim() ?? '';
    if (name.isEmpty) continue;
    groups.putIfAbsent(name.toLowerCase(), () => SeriesGroup(name, [])).books.add(b);
  }
  for (final g in groups.values) {
    g.books.sort((a, c) {
      final x = num.tryParse(a.seriesIndex?.trim() ?? ''), y = num.tryParse(c.seriesIndex?.trim() ?? '');
      if (x != null && y != null && x != y) return x.compareTo(y);
      if (x != null && y == null) return -1;
      if (x == null && y != null) return 1;
      final byIndex = naturalCompare(a.seriesIndex ?? '', c.seriesIndex ?? '');
      return byIndex != 0 ? byIndex : naturalCompare(a.title, c.title);
    });
  }
  return groups.values.toList()..sort((a, c) => naturalCompare(a.name.toLowerCase(), c.name.toLowerCase()));
}
