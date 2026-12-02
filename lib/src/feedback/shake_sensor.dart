// The phone's shake stream: user acceleration from the device sensor, run
// through a [ShakeDetector]. Only lib/main_phone.dart imports this file, so
// the desktop build never touches sensors_plus.

import 'dart:math' as math;

import 'package:sensors_plus/sensors_plus.dart';

import 'shake_detector.dart';

/// Emits an event each time the device is shaken. Listening starts the
/// sensor; cancelling stops it.
Stream<void> deviceShakes() {
  final detector = ShakeDetector();
  return userAccelerometerEventStream()
      .where(
        (e) => detector.add(
          math.sqrt(e.x * e.x + e.y * e.y + e.z * e.z),
          e.timestamp,
        ),
      )
      .map((_) {});
}
