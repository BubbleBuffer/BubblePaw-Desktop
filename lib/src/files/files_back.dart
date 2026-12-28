// Lets system Back leave an open file for its folder list before the
// workspace closes.

import 'package:flutter/foundation.dart';

/// The Files panes that can answer system Back right now.
class FilesBack extends ChangeNotifier {
  final Map<Object, VoidCallback> _handlers = {};
  bool _closed = false;

  bool get canCloseFile => _handlers.isNotEmpty;

  /// Registers [close] for [owner], or removes it when [close] is null.
  void set(Object owner, VoidCallback? close) {
    if (_closed) return;
    final had = _handlers[owner];
    if (close == null) {
      if (had == null) return;
      _handlers.remove(owner);
    } else {
      if (identical(had, close)) return;
      _handlers[owner] = close;
    }
    notifyListeners();
  }

  void remove(Object owner) {
    if (_closed) return;
    if (_handlers.remove(owner) != null) notifyListeners();
  }

  /// Closes the open file of the latest pane that offered to, if any.
  bool closeFile() {
    if (_handlers.isEmpty) return false;
    _handlers.values.last();
    return true;
  }

  @override
  void dispose() {
    _closed = true;
    _handlers.clear();
    super.dispose();
  }
}
