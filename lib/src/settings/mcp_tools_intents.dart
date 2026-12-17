// The commands of the Tools page, the MCP servers page and the MCP server
// form. Their pages answer them with `IntentAction`s in their own `Actions`,
// next to the state that does the work.
//
// Intents with a payload extend `ValueIntent`, so two of them are equal when
// their fields are.

import 'package:bb_ui/bb_ui.dart';
import 'package:flutter/widgets.dart';

// Tools.

/// Returns from a toolset's editor to the toolset list.
class CloseToolsetEditorIntent extends Intent {
  const CloseToolsetEditorIntent();
}

/// "New toolset" on the Tools page.
class NewToolsetIntent extends Intent {
  const NewToolsetIntent();
}

// MCP servers.

/// "Add server" on the MCP servers page.
class AddMcpServerIntent extends Intent {
  const AddMcpServerIntent();
}

/// "Edit" on a server's card.
class EditMcpServerIntent extends ValueIntent {
  const EditMcpServerIntent(this.server);
  final String server;
  @override
  List<Object?> get props => [server];
}

/// "Sign in" or "Sign in again" on a server's card.
class SignInMcpServerIntent extends ValueIntent {
  const SignInMcpServerIntent(this.server);
  final String server;
  @override
  List<Object?> get props => [server];
}

/// "Cancel" while a server waits for a sign-in in the browser.
class CancelMcpSignInIntent extends ValueIntent {
  const CancelMcpSignInIntent(this.server);
  final String server;
  @override
  List<Object?> get props => [server];
}

/// "Sign out" on a server's card.
class SignOutMcpServerIntent extends ValueIntent {
  const SignOutMcpServerIntent(this.server);
  final String server;
  @override
  List<Object?> get props => [server];
}

// MCP server form.

/// "Done" or "Add server" in the server form.
class SaveMcpServerIntent extends Intent {
  const SaveMcpServerIntent();
}

/// "Add variable" in the server form's environment variables.
class AddMcpEnvEntryIntent extends Intent {
  const AddMcpEnvEntryIntent();
}

/// "Add header" in the server form's headers.
class AddMcpHeaderEntryIntent extends Intent {
  const AddMcpHeaderEntryIntent();
}
