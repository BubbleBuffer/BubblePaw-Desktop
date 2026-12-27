import 'package:bb_ui/chat.dart';
import 'package:bb_ui/bb_ui.dart';
import 'package:flutter/widgets.dart';

/// A label, an optional hint and an error line around a control that is not a
/// text field (the kit's `Field` has its own): a segmented choice, a group of
/// rows.
class LabeledField extends StatelessWidget {
  const LabeledField({
    super.key,
    required this.label,
    required this.child,
    this.hint,
    this.error = '',
    this.bottom = Space.lg,
  });

  final String label;
  final String? hint;
  final String error;
  final Widget child;
  final double bottom;

  @override
  Widget build(BuildContext context) {
    final theme = context.bb;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            label,
            style: ts(
              theme.typeScale.uiSmall,
              theme.ink,
              weight: Weight.strong,
            ),
          ),
          if (hint != null)
            Padding(
              padding: const EdgeInsets.only(top: Space.hair),
              child: Text(
                hint!,
                style: ts(
                  theme.typeScale.uiSmall,
                  theme.muted,
                  weight: Weight.regular,
                ),
              ),
            ),
          const Gap(Space.xs),
          child,
          if (error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: Space.xs),
              child: Text(
                error,
                style: ts(theme.typeScale.uiSmall, theme.dangerInk),
              ),
            ),
        ],
      ),
    );
  }
}
