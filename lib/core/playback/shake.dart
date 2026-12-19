import 'dart:math' as math;

/// Spots a deliberate shake in accelerometer samples (gravity removed):
/// two jolts above [threshold] within [window], then a [cooldown].
class ShakeDetector {
  ShakeDetector({
    this.threshold = 12,
    this.window = const Duration(seconds: 1),
    this.cooldown = const Duration(seconds: 2),
  });

  final double threshold; // m/s²
  final Duration window;
  final Duration cooldown;
  DateTime? _firstJolt;
  DateTime? _lastShake;

  bool sample(double x, double y, double z, DateTime at) {
    if (math.sqrt(x * x + y * y + z * z) < threshold) return false;
    if (_lastShake != null && at.difference(_lastShake!) < cooldown) return false;
    final first = _firstJolt;
    if (first != null && at.difference(first) <= window) {
      _firstJolt = null;
      _lastShake = at;
      return true;
    }
    _firstJolt = at;
    return false;
  }
}
