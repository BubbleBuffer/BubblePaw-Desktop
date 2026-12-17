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

// Buttons of the remote access, trust, about and general pages.

/// "Try again" after the remote access settings failed to load.
class RetryRemoteLoadIntent extends Intent {
  const RetryRemoteLoadIntent();
}

/// "Manage key" opens the device key page.
class ManageDeviceKeyIntent extends Intent {
  const ManageDeviceKeyIntent();
}

/// "Copy" beside the device ID on the Remote access page.
class CopyRemoteDeviceIdIntent extends ValueIntent {
  const CopyRemoteDeviceIdIntent(this.id);
  final String id;
  @override
  List<Object?> get props => [id];
}

/// Shows or hides the whole fingerprint on a phone.
class ToggleFingerprintIntent extends Intent {
  const ToggleFingerprintIntent();
}

/// "Cancel" while waiting for the Cloudflare sign-in in the browser.
class CancelCloudflareSignInIntent extends Intent {
  const CancelCloudflareSignInIntent();
}

/// "Sign out" of Cloudflare.
class SignOutCloudflareIntent extends Intent {
  const SignOutCloudflareIntent();
}

/// "Save token" in the Cloudflare API token form.
class SaveCloudflareTokenIntent extends Intent {
  const SaveCloudflareTokenIntent();
}

/// "Cancel" in the Cloudflare API token form.
class CancelCloudflareTokenIntent extends Intent {
  const CancelCloudflareTokenIntent();
}

/// "Sign in with Cloudflare".
class SignInCloudflareIntent extends Intent {
  const SignInCloudflareIntent();
}

/// "Use an API token".
class UseCloudflareTokenIntent extends Intent {
  const UseCloudflareTokenIntent();
}

/// "Start again" under a share that is not running.
class StartSharingAgainIntent extends Intent {
  const StartSharingAgainIntent();
}

/// "Copy" beside the public address.
class CopyPublicAddressIntent extends ValueIntent {
  const CopyPublicAddressIntent(this.address);
  final String address;
  @override
  List<Object?> get props => [address];
}

/// "Download cloudflared".
class InstallCloudflaredIntent extends Intent {
  const InstallCloudflaredIntent();
}

/// "Update" the managed cloudflared.
class UpdateCloudflaredIntent extends Intent {
  const UpdateCloudflaredIntent();
}

/// "Choose file…" or "Choose another file…".
class ChooseCloudflaredIntent extends Intent {
  const ChooseCloudflaredIntent();
}

/// "Use managed copy" for cloudflared.
class UseManagedCloudflaredIntent extends Intent {
  const UseManagedCloudflaredIntent();
}

/// "Pair a device".
class PairDeviceIntent extends Intent {
  const PairDeviceIntent();
}

/// "Revoke" a paired device.
class RevokeDeviceIntent extends ValueIntent {
  const RevokeDeviceIntent(this.id);
  final String id;
  @override
  List<Object?> get props => [id];
}

/// "Try again" after the trusted workspaces failed to load.
class RetryTrustListIntent extends Intent {
  const RetryTrustListIntent();
}

/// "Revoke" a trusted workspace.
class RevokeTrustIntent extends ValueIntent {
  const RevokeTrustIntent(this.path);
  final String path;
  @override
  List<Object?> get props => [path];
}

/// "Review update" on the About page.
class ReviewUpdateIntent extends Intent {
  const ReviewUpdateIntent();
}

/// "Check for updates" on the About page.
class CheckForUpdatesIntent extends Intent {
  const CheckForUpdatesIntent();
}
