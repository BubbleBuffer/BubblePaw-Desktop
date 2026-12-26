// The phone's side of PlatformServices: links and the save dialog go through
// Android plugins. Only main_phone.dart imports this file, and the packages
// are the Android implementations alone, so the desktop builds carry neither.

import 'dart:typed_data';

import 'package:file_picker_platform_interface/file_picker_platform_interface.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import 'releases.dart';
import 'safe_link.dart';

const phoneServices = PlatformServices(
  open: openPhoneLink,
  saveKeyFile: savePhoneKeyFile,
  keyFileInDownloads: false,
);

/// Opens [url] in the phone's browser. Throws when no app can open it, and
/// for an address [safeLink] refuses.
Future<void> openPhoneLink(Uri url) async {
  final safe = safeLink(url);
  if (safe == null) throw StateError('Not a web or mail address.');
  final opened = await UrlLauncherPlatform.instance.launchUrl(
    safe.toString(),
    const LaunchOptions(mode: PreferredLaunchMode.externalApplication),
  );
  if (!opened) throw StateError('No app can open the link.');
}

/// Hands [contents] to the system's save dialog, which writes them where the
/// person chooses. Returns that place, or null when cancelled.
Future<String?> savePhoneKeyFile(String name, Uint8List contents) async {
  final saved = await FilePickerPlatform.instance.saveFile(
    fileName: name,
    bytes: contents,
    // Not a type Android knows, so it leaves the .bpkey ending alone.
    mimeType: 'application/octet-stream',
  );
  return saved?.toString();
}
