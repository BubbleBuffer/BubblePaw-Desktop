// The phone's system bars. The app draws edge to edge, so the status bar, the
// gesture bar and the keyboard cover whatever sits under them: this pads the
// screen by their size, paints the bars in the screen's colour and tells the
// system which icon colour reads on it.

import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../app_tokens.dart';

class PhoneInsets extends StatelessWidget {
  const PhoneInsets({super.key, required this.color, required this.child});

  /// What the bars are painted with.
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final top = media.viewPadding.top;
    // The keyboard is taller than the gesture bar and covers it, but it may
    // not leave the chat less than PhoneChrome.minPane.
    // ignore: bb_lints/no_window_size
    final room = media.size.height - top - PhoneChrome.minPane;
    final bottom = math.max(
      media.viewPadding.bottom,
      math.min(media.viewInsets.bottom, room),
    );
    final icons = color.computeLuminance() > PhoneChrome.lightLuminance
        ? Brightness.dark
        : Brightness.light;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: PhoneChrome.clear,
        statusBarIconBrightness: icons,
        systemNavigationBarColor: PhoneChrome.clear,
        systemNavigationBarIconBrightness: icons,
        systemNavigationBarContrastEnforced: false,
      ),
      child: ColoredBox(
        color: color,
        child: Padding(
          padding: EdgeInsets.only(top: top, bottom: bottom),
          // What is inside has been padded: it must not pad again.
          child: MediaQuery(
            data: media.copyWith(
              padding: media.padding.copyWith(top: 0, bottom: 0),
              viewPadding: media.viewPadding.copyWith(top: 0, bottom: 0),
              viewInsets: media.viewInsets.copyWith(bottom: 0),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}
