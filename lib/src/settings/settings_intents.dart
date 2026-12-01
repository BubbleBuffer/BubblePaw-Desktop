// The commands of the settings pages. A page answers the ones it sends with
// `IntentAction`s in its own `Actions`, next to the controller or state that
// does the work; the buttons and switches below it send them by name.
//
// Intents with a payload extend `ValueIntent`, so two of them are equal when
// their fields are (the control inventory in test/ relies on that).

import 'package:bb_ui/bb_ui.dart';
import 'package:flutter/widgets.dart';

import 'mcp_servers.dart' show EntrySource, McpEntry;

// Shared by the pages.

/// The compact top bar's back button.
class SettingsBackIntent extends Intent {
  const SettingsBackIntent();
}

// General.

class SetOpenAtLoginIntent extends ValueIntent {
  const SetOpenAtLoginIntent(this.on);
  final bool on;
  @override
  List<Object?> get props => [on];
}

class SetStartInTrayIntent extends ValueIntent {
  const SetStartInTrayIntent(this.on);
  final bool on;
  @override
  List<Object?> get props => [on];
}

class SetKeepInTrayIntent extends ValueIntent {
  const SetKeepInTrayIntent(this.on);
  final bool on;
  @override
  List<Object?> get props => [on];
}

/// "Save and restart" under the data directory.
class SaveDataDirectoryIntent extends Intent {
  const SaveDataDirectoryIntent();
}

/// "Cancel" under the data directory.
class CancelDataDirectoryIntent extends Intent {
  const CancelDataDirectoryIntent();
}

// About.

class SetAutomaticUpdatesIntent extends ValueIntent {
  const SetAutomaticUpdatesIntent(this.on);
  final bool on;
  @override
  List<Object?> get props => [on];
}

class OpenLicencesIntent extends Intent {
  const OpenLicencesIntent();
}

class SendFeedbackIntent extends Intent {
  const SendFeedbackIntent();
}

class ViewFeedbackIntent extends Intent {
  const ViewFeedbackIntent();
}

// Remote access, device key.

/// Opens the "Regenerate device key?" dialog.
class AskRegenerateKeyIntent extends Intent {
  const AskRegenerateKeyIntent();
}

/// "Import key" in the import dialog.
class ImportKeyIntent extends Intent {
  const ImportKeyIntent();
}

/// "Regenerate and clear pairings" in the regenerate dialog.
class RegenerateKeyIntent extends Intent {
  const RegenerateKeyIntent();
}

// Sharing.

/// "Share this host" on or off.
class SetSharingIntent extends ValueIntent {
  const SetSharingIntent(this.on);
  final bool on;
  @override
  List<Object?> get props => [on];
}

/// "Share automatically when the host starts" on or off.
class SetShareAtStartIntent extends ValueIntent {
  const SetShareAtStartIntent(this.on);
  final bool on;
  @override
  List<Object?> get props => [on];
}

// MCP servers.

/// "Remove server" in the edit dialog.
class RemoveMcpServerIntent extends Intent {
  const RemoveMcpServerIntent();
}

/// Where an environment variable, header or token takes its value from.
class SetEntrySourceIntent extends ValueIntent {
  const SetEntrySourceIntent(this.entry, this.source);
  final McpEntry entry;
  final EntrySource source;
  @override
  List<Object?> get props => [entry, source];
}

/// Drops an environment variable or header row from the form.
class RemoveEntryIntent extends ValueIntent {
  const RemoveEntryIntent(this.entry);
  final McpEntry entry;
  @override
  List<Object?> get props => [entry];
}

/// Turns a server on or off.
class SetServerEnabledIntent extends ValueIntent {
  const SetServerEnabledIntent(this.server, this.on);
  final String server;
  final bool on;
  @override
  List<Object?> get props => [server, on];
}

/// Turns one of a server's tools on or off.
class SetMcpToolEnabledIntent extends ValueIntent {
  const SetMcpToolEnabledIntent(this.server, this.tool, this.on);
  final String server;
  final String tool;
  final bool on;
  @override
  List<Object?> get props => [server, tool, on];
}

/// "Try again" after the server list failed to load.
class RetryMcpLoadIntent extends Intent {
  const RetryMcpLoadIntent();
}

// Skills.

/// "Try again" after the skill list failed to load.
class RetrySkillsLoadIntent extends Intent {
  const RetrySkillsLoadIntent();
}

/// Turns a skill on or off.
class SetSkillEnabledIntent extends ValueIntent {
  const SetSkillEnabledIntent(this.skill, this.on);
  final String skill;
  final bool on;
  @override
  List<Object?> get props => [skill, on];
}

// Tools.

/// "Try again" after the tool list failed to load.
class RetryToolsLoadIntent extends Intent {
  const RetryToolsLoadIntent();
}

/// Picks the toolset the main chat uses.
class ChooseMainToolsetIntent extends ValueIntent {
  const ChooseMainToolsetIntent(this.toolset);
  final String toolset;
  @override
  List<Object?> get props => [toolset];
}

/// "Delete toolset" in the toolset editor.
class DeleteToolsetIntent extends ValueIntent {
  const DeleteToolsetIntent(this.toolset);
  final String toolset;
  @override
  List<Object?> get props => [toolset];
}

// Models.

/// "Try again" after the provider list failed to load.
class RetryProvidersLoadIntent extends Intent {
  const RetryProvidersLoadIntent();
}

/// "Add key" or "Edit key" on a provider's card.
class EditProviderKeyIntent extends ValueIntent {
  const EditProviderKeyIntent(this.provider);
  final String provider;
  @override
  List<Object?> get props => [provider];
}

/// "Make default" on a model row; [model] is the qualified model id.
class MakeDefaultModelIntent extends ValueIntent {
  const MakeDefaultModelIntent(this.model);
  final String model;
  @override
  List<Object?> get props => [model];
}

/// "Remove key" in the provider key dialog.
class RemoveProviderKeyIntent extends Intent {
  const RemoveProviderKeyIntent();
}
