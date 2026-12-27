// Small parts the feedback sheet, the Feedback page and the saved
// confirmation share: a disclosure row and a block of monospace text with its
// redactions marked.

import 'package:bb_app/bb_app.dart' show redactionMark;
import 'package:bb_ui/chat.dart';
import 'package:bb_ui/bb_ui.dart';
import 'package:flutter/widgets.dart';

import '../app_tokens.dart';

/// A row that opens and closes a block: chevron, [title], and [summary] at
/// the right.
class DisclosureRow extends StatelessWidget {
  const DisclosureRow({
    super.key,
    required this.title,
    required this.summary,
    required this.expanded,
    required this.onTap,
  });

  final String title;
  final String summary;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.bb;
    return Semantics(
      button: true,
      expanded: expanded,
      label: '$title. $summary',
      excludeSemantics: true,
      child: Hover(
        onTap: onTap,
        lift: 0,
        borderRadius: BorderRadius.circular(Radii.md),
        background: theme.surface2,
        border: Border.all(color: theme.seam),
        padding: const EdgeInsets.symmetric(horizontal: Space.md),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: ControlSize.xl.height),
          child: Row(
            children: [
              Icon20(
                expanded ? Ico.chevronUp : Ico.chevronDown,
                size: IconSize.sm,
                color: theme.muted,
              ),
              const Gap(Space.sm),
              Text(
                title,
                style: ts(theme.typeScale.ui, theme.ink, weight: Weight.strong),
              ),
              const Spacer(),
              Flexible(
                child: Text(
                  summary,
                  overflow: TextOverflow.ellipsis,
                  style: ts(
                    theme.typeScale.uiSmall,
                    theme.muted,
                    weight: Weight.regular,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Monospace [text] in a scrolling box, each [redacted] marked.
class FbCodeBlock extends StatelessWidget {
  const FbCodeBlock({
    super.key,
    required this.text,
    required this.label,
    this.height = FeedbackSizes.codeBlock,
  });

  final String text;
  final String label;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = context.bb;
    final base = ts(
      theme.typeScale.uiSmall,
      theme.codeInk,
      mono: true,
      weight: Weight.regular,
    );
    final mark = base.copyWith(
      backgroundColor: theme.attention,
      color: theme.attentionInk,
    );
    final spans = <InlineSpan>[];
    var from = 0;
    for (final m in redactionMark.allMatches(text)) {
      if (m.start > from) {
        spans.add(TextSpan(text: text.substring(from, m.start)));
      }
      spans.add(TextSpan(text: m[0], style: mark));
      from = m.end;
    }
    if (from < text.length) spans.add(TextSpan(text: text.substring(from)));
    return Semantics(
      container: true,
      label: label,
      child: DecoratedBox(
        decoration: BlockDecoration(
          color: theme.codeBackground,
          border: Border.all(color: theme.seam),
          borderRadius: BorderRadius.circular(Radii.md),
        ),
        child: SizedBox(
          height: height,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Space.md),
            child: Text.rich(TextSpan(style: base, children: spans)),
          ),
        ),
      ),
    );
  }
}
