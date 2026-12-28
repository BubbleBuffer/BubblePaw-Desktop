// BubblePaw on a phone: a client for hosts it is paired with. There is no
// host on the device, so no sharing, tray, window or app updates.

import 'dart:async';
import 'dart:io';

import 'package:bb_files/system.dart';
import 'package:bb_ui/bb_ui.dart' show Density;
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/services.dart' show SystemChrome, SystemUiMode;
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import 'src/app.dart';
import 'src/app_licences.dart';
import 'src/config.dart';
import 'src/feedback/feedback_controller.dart';
import 'src/feedback/log_buffer.dart';
import 'src/feedback/shake_sensor.dart';
import 'src/host_controller.dart';
import 'src/platform/phone_services.dart';
import 'src/platform/drafts_store.dart';
import 'src/platform/qr_scan_page.dart';
import 'src/remote/link_scanner.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Draw behind the status and gesture bars; SystemInsets pads for them.
  unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
  registerFontLicences();
  registerCrateLicences(asset: phoneCratesAsset);
  installLogHooks();
  final support = await getApplicationSupportDirectory();
  final directory = Directory(support.path);
  linkScanner = scanQrCode;
  final controller = HostController(
    store: ConfigStore(directory),
    draftsStoreFor: (hostKey) => FileDraftsStore(directory, hostKey),
    log: LogBuffer.instance,
    localHost: false,
  );
  unawaited(controller.init());
  final feedback = FeedbackController.inside(
    directory,
    host: controller,
    log: LogBuffer.instance,
    // Android cannot open a folder.
    openFolderAt: null,
  );
  unawaited(feedback.load());
  runApp(
    BubblePawApp(
      controller: controller,
      feedback: feedback,
      services: phoneServices(systemFiles),
      // Shaking the phone opens the feedback sheet.
      shakes: deviceShakes(),
      // Touch sizes and type on a phone or tablet.
      density: Density.forPlatform(defaultTargetPlatform),
    ),
  );
}
