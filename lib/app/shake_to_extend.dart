import 'dart:async';

import 'package:sensors_plus/sensors_plus.dart';

import '../core/playback/shake.dart';
import 'app_model.dart';

/// While a sleep timer runs (and the setting is on), shaking the phone adds
/// five minutes. The sensor is only listened to while a timer runs.
class ShakeToExtend {
  ShakeToExtend(this.model);

  final AppModel model;
  StreamSubscription<UserAccelerometerEvent>? _sub;
  final _detector = ShakeDetector();

  void start() {
    model.controller.addListener(_check);
    model.addListener(_check);
    _check();
  }

  void _check() {
    final want = model.settings.sleepShakeToExtend && model.controller.sleepRemaining != null;
    if (want && _sub == null) {
      _sub = userAccelerometerEventStream(samplingPeriod: SensorInterval.gameInterval).listen(
        (e) {
          if (_detector.sample(e.x, e.y, e.z, DateTime.now())) model.controller.extendSleep();
        },
        onError: (_) {}, // no accelerometer: nothing to do
        cancelOnError: true,
      );
    } else if (!want && _sub != null) {
      _sub!.cancel();
      _sub = null;
    }
  }
}
