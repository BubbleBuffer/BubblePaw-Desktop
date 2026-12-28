// The commands of the device key page and the Remote access dialogs. The
// widget that does the work answers them with `IntentAction`s in its own
// `Actions`; the buttons send them by name.

import 'package:bb_ui/bb_ui.dart';
import 'package:flutter/widgets.dart';

/// "Remote access" at the top of the device key page.
class DeviceKeyBackIntent extends Intent {
  const DeviceKeyBackIntent();
}

/// "Copy" beside the device ID.
class CopyDeviceIdIntent extends Intent {
  const CopyDeviceIdIntent();
}

/// "Export…" opens the export dialog.
class OpenKeyExportIntent extends Intent {
  const OpenKeyExportIntent();
}

/// "Import…" opens the import dialog.
class OpenKeyImportIntent extends Intent {
  const OpenKeyImportIntent();
}

/// "Save key file" in the export dialog.
class SaveKeyFileIntent extends Intent {
  const SaveKeyFileIntent();
}

/// "Choose file…" in the import dialog.
class ChooseKeyFileIntent extends Intent {
  const ChooseKeyFileIntent();
}

/// "Cancel" in the provider key dialog (clears what was typed, then closes).
class CancelProviderKeyIntent extends Intent {
  const CancelProviderKeyIntent();
}

/// "Save key" in the provider key dialog.
class SaveProviderKeyIntent extends Intent {
  const SaveProviderKeyIntent();
}

// Pairing dialog.

/// "Retry" when the pairing code could not be made.
class MakePairingCodeIntent extends Intent {
  const MakePairingCodeIntent();
}

/// "Copy pairing link" on the code step.
class CopyPairingLinkIntent extends Intent {
  const CopyPairingLinkIntent();
}

/// "New code" on the code step.
class NewPairingCodeIntent extends Intent {
  const NewPairingCodeIntent();
}

/// "They don't match" on the number step: declines and closes.
class PairingMismatchIntent extends Intent {
  const PairingMismatchIntent();
}

/// "They match" on the number step.
class PairingMatchIntent extends Intent {
  const PairingMatchIntent();
}

// Hosts.

/// "Add a host" over the list of hosts.
class OpenAddHostDialogIntent extends Intent {
  const OpenAddHostDialogIntent();
}

/// "Retry" after the list of hosts failed to load.
class ReloadHostsIntent extends Intent {
  const ReloadHostsIntent();
}

/// "Remove" on a saved host (asks first).
class RemoveHostIntent extends ValueIntent {
  const RemoveHostIntent(this.id);
  final String id;
  @override
  List<Object?> get props => [id];
}

// The add-host dialog.

/// "Scan QR code".
class ScanHostCodeIntent extends Intent {
  const ScanHostCodeIntent();
}

/// "Connect" with the pasted pairing link.
class ConnectHostIntent extends Intent {
  const ConnectHostIntent();
}

/// "Cancel" while the host confirms the number.
class CancelAddHostIntent extends Intent {
  const CancelAddHostIntent();
}

/// Closes the add-host dialog or screen.
class CloseAddHostIntent extends Intent {
  const CloseAddHostIntent();
}
