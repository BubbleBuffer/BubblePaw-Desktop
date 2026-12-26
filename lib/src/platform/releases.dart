// What Settings asks the operating system: opening a link or a folder.
// Platform adapters, so the pages stay free of dart:io and tests pass fakes.
// Release lookups live in updates/update_controller.dart.

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'key_files.dart';
import 'safe_link.dart';

/// Opens [url] in the person's browser, on Windows and Linux. The phone uses
/// phone_services.dart. Throws for an address [safeLink] refuses.
Future<void> openLink(Uri url) async {
  final safe = safeLink(url);
  if (safe == null) throw StateError('Not a web or mail address.');
  final target = safe.toString();
  if (Platform.isWindows) {
    await Process.start('rundll32', ['url.dll,FileProtocolHandler', target]);
  } else {
    await Process.start('xdg-open', [target]);
  }
}

/// Opens the folder [path] in the file manager. Desktop only: a phone has no
/// way to open one, and shows no control for it.
Future<void> openFolder(String path) async {
  if (Platform.isWindows) {
    await Process.start('explorer.exe', [path]);
  } else {
    await Process.start('xdg-open', [path]);
  }
}

/// The platform's side of Settings, replaceable in tests. The defaults are the
/// desktop's; main_phone.dart passes the phone's (phone_services.dart).
class PlatformServices {
  const PlatformServices({
    this.open = openLink,
    this.saveKeyFile = saveKeyFileToDownloads,
    this.keyFileInDownloads = true,
    this.pickKeyFile = pickKeyFilePath,
    this.pickCloudflared = pickCloudflaredPath,
    this.copy = copyToClipboard,
  });

  final Future<void> Function(Uri url) open;

  /// Saves the contents of an exported key file and returns where they went;
  /// null when cancelled. On desktop it is a new file in Downloads and never
  /// asks; it throws [KeyFileException] when that cannot be done.
  final Future<String?> Function(String suggestedName, Uint8List contents)
  saveKeyFile;

  /// Whether [saveKeyFile] puts the file in Downloads, so the saved note can
  /// say so.
  final bool keyFileInDownloads;

  /// A key file to import; null when cancelled.
  final Future<String?> Function() pickKeyFile;

  /// The `cloudflared` program to use; null when cancelled.
  final Future<String?> Function() pickCloudflared;

  /// Puts text on the clipboard.
  final Future<void> Function(String text) copy;
}
