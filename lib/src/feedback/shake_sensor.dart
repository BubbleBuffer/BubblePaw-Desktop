// The phone's shake stream: the accelerometer, run through bb_app's shake
// rule. Only lib/main_phone.dart imports this file, so the desktop build never
// touches sensors_plus.

import 'package:bb_app/bb_app.dart';
import 'package:sensors_plus/sensors_plus.dart';

/// Emits an event each time the device is shaken. Listening starts the
/// sensor; cancelling stops it.
Stream<void> deviceShakes() {
  final detector = ShakeDetector();
  return accelerometerEventStream(samplingPeriod: SensorInterval.gameInterval)
      .where((e) => detector.add(e.x, e.y, e.z, e.timestamp))
      .map((_) {});
}
