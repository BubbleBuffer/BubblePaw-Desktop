// What Desktop remembers for a feedback report: its own last log lines and
// errors, and what it observed about the host (start, attach, exit, stderr
// tails). Memory only, never written to disk.
//
// The host's own log is not available, so the host channel is what Desktop
// saw. bb_app redacts both channels on the way in; the report redacts again.

import 'package:bb_app/bb_app.dart' as bb;
import 'package:bb_app/error_hooks.dart';
import 'package:flutter/foundation.dart';

class LogBuffer {
  LogBuffer({DateTime Function()? now})
    : _desktop = bb.LogBuffer(keepPaths: true, now: now),
      _host = bb.LogBuffer(keepPaths: true, now: now);

  /// The app-wide buffer the error hooks and `debugPrint` feed.
  static final LogBuffer instance = LogBuffer();

  final bb.LogBuffer _desktop, _host;

  /// Desktop's own lines, oldest first.
  List<bb.LogLine> get desktopLines => _desktop.lines;

  /// What Desktop observed about the host, oldest first.
  List<bb.LogLine> get hostLines => _host.lines;

  /// Oldest first.
  List<bb.LoggedError> get errors => _desktop.errors;

  void desktop(String text) => _desktop.add(text);

  void host(String text) => _host.add(text);

  void addError(Object error, StackTrace? stack, {required String source}) =>
      _desktop.addError(error, stack, source: source);
}

bool _printHooked = false;

/// Records uncaught Flutter and platform errors, and `debugPrint` output, into
/// [LogBuffer.instance]. The usual reporting still happens.
void installLogHooks() {
  final target = LogBuffer.instance;
  installErrorHooks(target.addError);
  if (_printHooked) return;
  _printHooked = true;
  final previousPrint = debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) {
    if (message != null) target.desktop(message);
    previousPrint(message, wrapWidth: wrapWidth);
  };
}
