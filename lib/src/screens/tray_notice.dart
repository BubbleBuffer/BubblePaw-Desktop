// The one-time notice after the window first closes to the tray. It waits
// here until the window is shown again.

import 'package:bb_ui/chat.dart';
import 'package:bb_ui/bb_ui.dart';
import 'package:flutter/widgets.dart';

import 'screen_intents.dart';

class TrayNotice extends StatelessWidget {
  const TrayNotice({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = context.bb;
    return Semantics(
      liveRegion: true,
      container: true,
      child: DecoratedBox(
        key: const ValueKey('tray-notice'),
        decoration: BlockDecoration(
          color: theme.surface,
          borderRadius: BorderRadius.circular(Radii.lg),
          border: Border.all(color: theme.thread),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.lg,
            Space.sm,
            Space.sm,
            Space.sm,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon20(Ico.info, size: IconSize.md, color: theme.muted),
              const Gap(Space.md),
              Flexible(
                child: Text(
                  'BubblePaw is still running in the tray',
                  style: ts(theme.typeScale.ui, theme.ink),
                ),
              ),
              const Gap(Space.md),
              Button.quiet(
                label: 'Dismiss',
                key: const ValueKey('tray-notice-dismiss'),
                intent: const DismissTrayNoticeIntent(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
