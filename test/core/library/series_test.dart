import 'package:flutter_test/flutter_test.dart';
import 'package:swiftbook/core/library/library_store.dart';
import 'package:swiftbook/core/library/series.dart';

Book b(String title, {String? series, String? index}) => Book()
  ..title = title
  ..series = series
  ..seriesIndex = index;

void main() {
  test('groups by series, ordered by series name, books by their number', () {
    final groups = groupBySeries([
      b('Third', series: 'Saga', index: '3'),
      b('Alone'),
      b('First', series: 'Saga', index: '1'),
      b('Tenth', series: 'Saga', index: '10'),
      b('Other', series: 'Another'),
      b('Half', series: 'Saga', index: '2.5'),
    ]);
    expect(groups.map((g) => g.name), ['Another', 'Saga']);
    expect(groups[1].books.map((x) => x.title), ['First', 'Half', 'Third', 'Tenth']);
  });

  test('books without a series are left out', () {
    expect(groupBySeries([b('Alone'), b('Blank', series: '  ')]), isEmpty);
  });

  test('series names match without caring about case or spaces', () {
    final g = groupBySeries([b('A', series: 'The Saga', index: '1'), b('B', series: 'the saga ', index: '2')]);
    expect(g.single.books, hasLength(2));
    expect(g.single.name, 'The Saga');
  });
}
