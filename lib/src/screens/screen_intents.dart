// The commands of the app shell and its notices. The shell (`AppShell` in
// app.dart) answers them with `IntentAction`s next to the controllers that own
// the state; the buttons that send them live in lib/src/screens.

import 'package:bb_ui/bb_ui.dart';
import 'package:flutter/widgets.dart';

/// Starts the local host again (the stopped and failed notices).
class RestartHostIntent extends Intent {
  const RestartHostIntent();
}

/// Opens Settings from a notice or the phone's home.
class OpenSettingsIntent extends Intent {
  const OpenSettingsIntent();
}

/// Closes the notice that says a saved host could not be opened.
class DismissHostOpenNoticeIntent extends Intent {
  const DismissHostOpenNoticeIntent();
}

/// Opens the folder a feedback report was saved to.
class OpenSavedFeedbackIntent extends Intent {
  const OpenSavedFeedbackIntent();
}

/// Closes the "saved to feedback" notice.
class DismissSavedFeedbackIntent extends Intent {
  const DismissSavedFeedbackIntent();
}

/// Opens Settings, Models, from the "no provider" notice.
class OpenModelsIntent extends Intent {
  const OpenModelsIntent();
}

/// Closes the "no provider" notice.
class DismissNeedsSetupIntent extends Intent {
  const DismissNeedsSetupIntent();
}

/// Closes the "trust this workspace?" prompt without trusting it.
class DismissTrustPromptIntent extends Intent {
  const DismissTrustPromptIntent();
}

/// Closes the "still running in the tray" notice.
class DismissTrayNoticeIntent extends Intent {
  const DismissTrayNoticeIntent();
}

/// Closes the diff review over the workbench.
class CloseDiffReviewIntent extends Intent {
  const CloseDiffReviewIntent();
}

/// The phone home's button: adds a host, or lists the saved ones.
class PhoneHomeActionIntent extends Intent {
  const PhoneHomeActionIntent();
}

// Trust notice.

/// Trusts the workspace whose notice is showing.
class TrustWorkspaceIntent extends Intent {
  const TrustWorkspaceIntent();
}

// Update dialog.

/// Remembers the offered update version and stops offering it.
class SkipUpdateIntent extends Intent {
  const SkipUpdateIntent();
}

/// Closes the update dialog for now; the offer stays on the About page.
class LaterUpdateIntent extends Intent {
  const LaterUpdateIntent();
}

/// Starts downloading the offered update, or tries again after a failure.
class DownloadUpdateIntent extends Intent {
  const DownloadUpdateIntent();
}

/// Cancels the update download in progress.
class CancelUpdateDownloadIntent extends Intent {
  const CancelUpdateDownloadIntent();
}

/// Runs the update installer and restarts the app.
class InstallUpdateIntent extends Intent {
  const InstallUpdateIntent();
}

/// Copies the downloaded update file's path to the clipboard.
class CopyUpdatePathIntent extends ValueIntent {
  const CopyUpdatePathIntent(this.path);
  final String path;
  @override
  List<Object?> get props => [path];
}
