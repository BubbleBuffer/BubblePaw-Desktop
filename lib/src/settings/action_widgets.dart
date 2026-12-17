// Parts for the Core page, About's Updates and the update dialog: a notice,
// key/value rows and a link button.

import 'package:agent_kit/agent_kit.dart';
import 'package:bb_ui/bb_ui.dart';
import 'package:flutter/widgets.dart';

import '../app_tokens.dart';

enum NoticeTone { danger, attention, good, info }

/// A short block of words with a glyph, for something that went wrong, needs
/// care, or worked.
class NoticeBox extends StatelessWidget {
  const NoticeBox({
    super.key,
    required this.tone,
    required this.child,
    this.trailing,
  });

  final NoticeTone tone;
  final Widget child;

  /// An action at the end of the notice.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = context.bb;
    final (Color fill, Color ink, Ico glyph) = switch (tone) {
      NoticeTone.danger => (theme.danger, theme.dangerInk, Ico.circleAlert),
      NoticeTone.attention => (
        theme.attention,
        theme.attentionInk,
        Ico.circleAlert,
      ),
      NoticeTone.good => (
        theme.constructive,
        theme.constructiveInk,
        Ico.circleCheck,
      ),
      NoticeTone.info => (theme.information, theme.informationInk, Ico.info),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(Radii.lg),
      ),
      child: Padding(
        padding: const EdgeInsets.all(Space.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: Space.hair),
              child: Icon20(glyph, size: IconSize.sm, color: ink),
            ),
            const Gap(Space.sm),
            Expanded(
              child: DefaultTextStyle(
                style: ts(theme.typeScale.ui, ink),
                child: child,
              ),
            ),
            if (trailing != null) ...[const Gap(Space.md), trailing!],
          ],
        ),
      ),
    );
  }
}

/// One line of a key/value table: a muted name and a value, mono by default.
class SettingsKeyValueRow extends StatelessWidget {
  const SettingsKeyValueRow(
    this.name,
    this.value, {
    super.key,
    this.valueKey,
    this.mono = true,
    this.trailing,
  });

  final String name;
  final String value;
  final Key? valueKey;
  final bool mono;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = context.bb;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.md,
        vertical: Space.sm,
      ),
      child: context.touch
          // The name over the value: beside it the value wraps mid-token.
          ? Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: ts(
                          theme.typeScale.uiSmall,
                          theme.muted,
                          weight: Weight.regular,
                        ),
                      ),
                      Text(
                        value,
                        key: valueKey,
                        style: ts(
                          theme.typeScale.ui,
                          theme.ink,
                          mono: mono,
                          weight: mono ? Weight.regular : null,
                        ),
                      ),
                    ],
                  ),
                ),
                if (trailing != null) ...[const Gap(Space.sm), trailing!],
              ],
            )
          : Row(
              children: [
                SizedBox(
                  width: SettingsSizes.factLabel,
                  child: Text(
                    name,
                    style: ts(
                      theme.typeScale.ui,
                      theme.muted,
                      weight: Weight.regular,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    value,
                    key: valueKey,
                    style: ts(
                      theme.typeScale.ui,
                      theme.ink,
                      mono: mono,
                      weight: mono ? Weight.regular : null,
                    ),
                  ),
                ),
                if (trailing != null) ...[const Gap(Space.sm), trailing!],
              ],
            ),
    );
  }
}

/// A text link that opens in the browser.
class LinkButton extends StatelessWidget {
  const LinkButton({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = context.bb;
    return Semantics(
      link: true,
      label: label,
      excludeSemantics: true,
      child: Hover(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Radii.sm),
        padding: const EdgeInsets.symmetric(vertical: Space.xxs),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: ts(
                theme.typeScale.ui,
                theme.accentInk,
                weight: Weight.strong,
              ),
            ),
            const Gap(Space.xxs),
            Icon20(Ico.externalLink, size: IconSize.xs, color: theme.accentInk),
          ],
        ),
      ),
    );
  }
}

/// `12.3 of 42.1 MB`
String megabytes(int received, int? total) {
  String mb(int bytes) => (bytes / (1024 * 1024)).toStringAsFixed(1);
  return total == null
      ? '${mb(received)} MB'
      : '${mb(received)} of ${mb(total)} MB';
}
