// The commands of the Feedback page. The page answers them with
// `IntentAction`s next to the controller and state that do the work; its
// buttons send them by name.
//
// Intents with a payload extend `ValueIntent`, so two of them are equal when
// their fields are (the control inventory in test/ relies on that).

import 'package:bb_ui/bb_ui.dart';
import 'package:flutter/widgets.dart';

/// Opens the folder feedback reports are saved in.
class OpenFeedbackFolderIntent extends Intent {
  const OpenFeedbackFolderIntent();
}

/// Opens one saved report's folder.
class OpenFeedbackReportIntent extends ValueIntent {
  const OpenFeedbackReportIntent(this.id);
  final String id;
  @override
  List<Object?> get props => [id];
}

/// Copies one saved report's Markdown to the clipboard.
class CopyFeedbackReportIntent extends ValueIntent {
  const CopyFeedbackReportIntent(this.id);
  final String id;
  @override
  List<Object?> get props => [id];
}

/// Asks, then deletes one saved report.
class DeleteFeedbackReportIntent extends ValueIntent {
  const DeleteFeedbackReportIntent(this.id);
  final String id;
  @override
  List<Object?> get props => [id];
}
