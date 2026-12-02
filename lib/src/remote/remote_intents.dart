// The commands of a saved host's workbench. The widgets that send them sit in
// remote_rail.dart and remote_workbench.dart; the workbench state answers them.

import 'package:flutter/widgets.dart';

/// Starts a chat in the project the picker shows.
class RailNewChatIntent extends Intent {
  const RailNewChatIntent();
}

/// Asks the host for its chat list again after it failed to answer.
class RetryChatListIntent extends Intent {
  const RetryChatListIntent();
}
