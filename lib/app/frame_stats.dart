import 'dart:async';
import 'dart:ui' show FramePhase, FrameTiming;

import 'package:flutter/scheduler.dart';

/// Frame timing log for checking smoothness on a real phone. Only on in a
/// build made with --dart-define=FRAME_STATS=true; otherwise it does nothing.
///
/// Every two seconds with frames in it, prints one `FRAMESTATS` line:
/// the time between frames (8.3 ms at 120 Hz), and how long the UI and
/// raster threads took per frame. A frame is late when either thread takes
/// longer than one refresh.
class FrameStats {
  static const enabled = bool.fromEnvironment('FRAME_STATS');

  final _vsync = <int>[];
  final _build = <int>[];
  final _raster = <int>[];

  void start() {
    if (!enabled) return;
    SchedulerBinding.instance.addTimingsCallback(_add);
    Timer.periodic(const Duration(seconds: 2), (_) => _report());
  }

  void _add(List<FrameTiming> timings) {
    for (final t in timings) {
      _vsync.add(t.timestampInMicroseconds(FramePhase.vsyncStart));
      _build.add(t.buildDuration.inMicroseconds);
      _raster.add(t.rasterDuration.inMicroseconds);
    }
  }

  void _report() {
    if (_build.isEmpty) return;
    _vsync.sort();
    final gaps = [
      for (var i = 1; i < _vsync.length; i++)
        if (_vsync[i] - _vsync[i - 1] < 50000) _vsync[i] - _vsync[i - 1],
    ]..sort();
    final gap = gaps.isEmpty ? 0 : gaps[gaps.length ~/ 2];
    final budget = gap == 0 ? 8333 : gap;
    var late = 0;
    for (var i = 0; i < _build.length; i++) {
      if (_build[i] > budget || _raster[i] > budget) late++;
    }
    String ms(int us) => (us / 1000).toStringAsFixed(1);
    int p90(List<int> xs) => (List.of(xs)..sort())[(xs.length * 0.9).floor().clamp(0, xs.length - 1)];
    int max(List<int> xs) => xs.reduce((a, b) => a > b ? a : b);
    // ignore: avoid_print
    print(
      'FRAMESTATS frames=${_build.length} gap=${ms(gap)}ms '
      'build p90=${ms(p90(_build))} max=${ms(max(_build))} '
      'raster p90=${ms(p90(_raster))} max=${ms(max(_raster))} late=$late',
    );
    _vsync.clear();
    _build.clear();
    _raster.clear();
  }
}
