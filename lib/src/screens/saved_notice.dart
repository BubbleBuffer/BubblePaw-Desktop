// The confirmation after feedback is saved: where it went, with a way to open
// the folder. It stays until dismissed.

import 'package:bb_ui/chat.dart';
import 'package:bb_ui/bb_ui.dart';
import 'package:flutter/widgets.dart';

import 'screen_intents.dart';

class SavedNotice extends StatelessWidget {
  const SavedNotice({super.key, required this.id, this.canOpen = true});

  /// The folder name of the saved report.
  final String id;

  /// Whether the folder can be opened from here (not on a phone).
  final bool canOpen;

  @override
  Widget build(BuildContext context) {
    final theme = context.bb;
    return Semantics(
      liveRegion: true,
      container: true,
      child: DecoratedBox(
        key: const ValueKey('feedback-saved'),
        decoration: BlockDecoration(
          color: theme.surface,
          borderRadius: context.shape.panel,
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
              Icon20(
                Ico.circleCheck,
                size: IconSize.sm,
                color: theme.constructiveInk,
              ),
              const Gap(Space.md),
              Flexible(
                child: Text(
                  'Saved to feedback/$id',
                  style: ts(theme.typeScale.ui, theme.ink),
                ),
              ),
              const Gap(Space.md),
              if (canOpen)
                Button.quiet(
                  label: 'Open',
                  semanticLabel: 'Open folder',
                  key: const ValueKey('feedback-saved-open'),
                  intent: const OpenSavedFeedbackIntent(),
                ),
              Button.quiet(
                label: 'Dismiss',
                key: const ValueKey('feedback-saved-dismiss'),
                intent: const DismissSavedFeedbackIntent(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
