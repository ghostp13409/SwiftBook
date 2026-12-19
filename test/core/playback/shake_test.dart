import 'package:flutter_test/flutter_test.dart';
import 'package:swiftbook/core/playback/shake.dart';

void main() {
  final t0 = DateTime(2026, 12, 19, 23);
  DateTime at(int ms) => t0.add(Duration(milliseconds: ms));

  test('two strong jolts within a second count as a shake', () {
    final s = ShakeDetector();
    expect(s.sample(15, 0, 0, at(0)), isFalse);
    expect(s.sample(-14, 2, 0, at(300)), isTrue);
  });

  test('one jolt, or gentle movement, is not a shake', () {
    final s = ShakeDetector();
    expect(s.sample(15, 0, 0, at(0)), isFalse);
    expect(s.sample(3, 2, 1, at(200)), isFalse);
    expect(s.sample(15, 0, 0, at(1500)), isFalse); // too long after the first
  });

  test('a shake is counted once, then waits before counting again', () {
    final s = ShakeDetector();
    s.sample(15, 0, 0, at(0));
    expect(s.sample(15, 0, 0, at(200)), isTrue);
    expect(s.sample(15, 0, 0, at(400)), isFalse);
    expect(s.sample(15, 0, 0, at(600)), isFalse);
    s.sample(15, 0, 0, at(2600));
    expect(s.sample(15, 0, 0, at(2800)), isTrue);
  });
}
