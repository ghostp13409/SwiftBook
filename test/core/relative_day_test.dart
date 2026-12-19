import 'package:flutter_test/flutter_test.dart';
import 'package:swiftbook/core/format.dart';

void main() {
  final now = DateTime(2026, 12, 19, 14, 30);

  test('same day reads "today at" with the time', () {
    expect(relativeDay(DateTime(2026, 12, 19, 9, 5), now: now), 'today at 09:05');
  });

  test('the day before reads "yesterday at", even under 24 hours ago', () {
    expect(relativeDay(DateTime(2026, 12, 18, 23, 59), now: now), 'yesterday at 23:59');
  });

  test('older days this year read as day and month', () {
    expect(relativeDay(DateTime(2026, 12, 17, 8), now: now), '17 Dec');
  });

  test('other years add the year', () {
    expect(relativeDay(DateTime(2025, 3, 2), now: now), '2 Mar 2025');
  });
}
