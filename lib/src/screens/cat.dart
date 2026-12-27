// The cat that keeps the empty and the waiting places company, as picked in
// Settings > General.

import 'package:bb_mascots/bb_mascots.dart';
import 'package:flutter/widgets.dart';

import '../preferences.dart';

class Cat extends StatelessWidget {
  const Cat({
    super.key,
    required this.setting,
    required this.pose,
    required this.size,
    this.named = false,
  });

  final MascotSetting setting;
  final MascotPose pose;
  final double size;

  /// Whether a screen reader says its name; it is decoration otherwise.
  final bool named;

  @override
  Widget build(BuildContext context) => MascotView(
    // Null is the one that fits the theme.
    mascot: switch (setting) {
      MascotSetting.automatic => null,
      MascotSetting.bubbles => Mascot.bubbles,
      MascotSetting.baron => Mascot.baron,
    },
    pose: pose,
    size: size,
    named: named,
  );
}
