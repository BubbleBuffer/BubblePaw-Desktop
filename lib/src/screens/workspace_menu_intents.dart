// The workspace menu and host sheet's commands. Each screen answers them with
// `IntentAction`s in the `Actions` it places inside its route content.

import 'package:bb_ui/bb_ui.dart';
import 'package:flutter/widgets.dart';

/// Picks a host in the switcher; null picks this computer.
class PickHostIntent extends ValueIntent {
  const PickHostIntent(this.id);
  final String? id;
  @override
  List<Object?> get props => [id];
}

/// Picks the workspace at [path] from the recent list.
class PickWorkspaceIntent extends ValueIntent {
  const PickWorkspaceIntent(this.path);
  final String path;
  @override
  List<Object?> get props => [path];
}

/// "Add a host" in the host switcher.
class AddHostIntent extends Intent {
  const AddHostIntent();
}

/// "Open folder…" in the workspace menu.
class OpenFolderIntent extends Intent {
  const OpenFolderIntent();
}
