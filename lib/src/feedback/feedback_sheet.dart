// Send feedback: the kit's sheet with the diagnostics as they will be saved
// and, when a chat is open, an option to attach its last 20 messages. Save
// writes the report on this computer; nothing is sent.

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:bb_app/bb_app.dart' show redactionMark;
import 'package:bb_ui/feedback_sheet.dart' as kit;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'feedback_controller.dart';

/// The window as a PNG, taken before the sheet opens.
class WindowShot {
  const WindowShot(this.png, this.size);

  final Uint8List png;

  /// The window's size in logical pixels.
  final Size size;
}

/// Captures the [RepaintBoundary] behind [key]; null when it cannot (nothing
/// drawn yet, or the engine did not answer in time).
Future<WindowShot?> captureWindow(GlobalKey key) async {
  try {
    final boundary =
        key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null || boundary.debugNeedsPaint) return null;
    final ratio = ui.PlatformDispatcher.instance.views.isEmpty
        ? 1.0
        : ui.PlatformDispatcher.instance.views.first.devicePixelRatio;
    final image = await boundary.toImage(pixelRatio: ratio);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (data == null) return null;
    return WindowShot(data.buffer.asUint8List(), boundary.size);
  } on Object {
    return null;
  }
}

/// Opens the sheet over [context]. [shot] is the window taken beforehand.
/// Completes when the sheet closes; the controller then holds the saved id
/// when a report was saved.
Future<void> showFeedbackSheet(
  BuildContext context, {
  required FeedbackController controller,
  WindowShot? shot,
}) async {
  if (controller.sheetOpen) return;
  controller.sheetOpen = true;
  controller.log.desktop('feedback sheet opened');
  FeedbackChat? chat;
  try {
    await kit.showFeedbackSheet(
      context,
      screenshot: shot?.png,
      details: controller.diagnostics(),
      mark: redactionMark,
      attachment: controller.host.currentChatId == null
          ? null
          : kit.FeedbackAttachment(
              label: 'Attach the last 20 messages of this chat',
              title: 'Chat messages',
              load: () async {
                chat = await controller.openChat();
                if (chat == null) throw Exception('The host has no such chat');
                return controller.chatMarkdown(chat!);
              },
            ),
      sendLabel: 'Save',
      failure: 'The report was not saved in ${controller.location}.',
      onSend: (message) => controller.save(
        text: message.text,
        diagnostics: message.details,
        screenshot: message.screenshot,
        screenshotNote: shot == null
            ? null
            : 'this window, ${shot.size.width.round()}x${shot.size.height.round()}, '
                  'taken before the sheet opened',
        chat: message.attachment == null ? null : chat,
      ),
    );
  } finally {
    controller.sheetOpen = false;
  }
}
