// The shake rule, without a sensor: one spike at or above the threshold is a
// shake, then samples are ignored for the debounce window (fixed from the
// shake, never extended by the samples inside it).

import 'package:bubblepaw_desktop/src/feedback/shake_detector.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('shake detector: threshold, debounce window, window not extended', () {
    final t0 = DateTime(2026, 12, 2, 12);
    DateTime at(int ms) => t0.add(Duration(milliseconds: ms));
    final d = ShakeDetector();
    const hard = shakeThreshold;

    expect(d.add(hard - 0.1, at(0)), isFalse, reason: 'below threshold');
    expect(d.add(hard, at(100)), isTrue, reason: 'at threshold fires');
    expect(d.add(hard * 2, at(1000)), isFalse, reason: 'inside the debounce');
    expect(
      d.add(hard * 2, at(1900)),
      isFalse,
      reason:
          'still inside; the '
          'ignored samples did not move the window',
    );
    expect(
      d.add(hard, at(2100)),
      isTrue,
      reason:
          'window ended 2 s after '
          'the shake, not after the last ignored sample',
    );
    expect(d.add(hard, at(2200)), isFalse, reason: 'debounced again');
  });
}
