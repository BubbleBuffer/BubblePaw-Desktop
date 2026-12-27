// The phone's side of PlatformServices: links go through an Android plugin.
// Only main_phone.dart imports this file, and the package is the Android
// implementation alone, so the desktop builds do not carry it.

import 'package:bb_files/bb_files.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import 'releases.dart';
import 'safe_link.dart';

/// An exported key goes to the system's save dialog of [files].
PlatformServices phoneServices(Files files) => PlatformServices(
  open: openPhoneLink,
  files: files,
  saveKeyFile: (name, contents) async {
    final saved = await files.save(name, contents);
    return saved == null ? null : saved.path ?? name;
  },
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
