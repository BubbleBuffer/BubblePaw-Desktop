// Decides from acceleration samples whether the phone was shaken. Pure, so
// tests run without a sensor.

/// The acceleration (m/s^2, gravity removed) at or above which a sample counts
/// as a shake: about 2 g.
const shakeThreshold = 20.0;

/// After a shake, samples are ignored for this long. A debounce window is
/// fixed from the shake, so samples inside it do not extend it.
const shakeDebounce = Duration(seconds: 2);

/// A single spike above [threshold] is a shake; no gesture counting.
class ShakeDetector {
  ShakeDetector({
    this.threshold = shakeThreshold,
    this.debounce = shakeDebounce,
  });

  final double threshold;
  final Duration debounce;

  DateTime? _last;

  /// Feeds one sample: [magnitude] is the length of the user acceleration
  /// vector in m/s^2, [time] when it was taken. True when it is a shake.
  bool add(double magnitude, DateTime time) {
    final last = _last;
    if (last != null && time.difference(last) < debounce) return false;
    if (magnitude < threshold) return false;
    _last = time;
    return true;
  }
}
