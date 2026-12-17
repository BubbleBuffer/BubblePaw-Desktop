// Feedback: the reports saved on this computer, with a way to write a new one.
// Reports are plain files; nothing is uploaded.

import 'dart:async';

import 'package:agent_kit/agent_kit.dart';
import 'package:bb_ui/bb_ui.dart';
import 'package:flutter/widgets.dart';

import '../feedback/feedback_controller.dart';
import '../feedback/feedback_intents.dart';
import '../feedback/feedback_store.dart';
import '../feedback/report.dart';
import 'settings_intents.dart';
import 'settings_widgets.dart';

class FeedbackPage extends StatelessWidget {
  const FeedbackPage({
    super.key,
    required this.feedback,
    required this.onSend,
    this.onBack,
  });

  final FeedbackController feedback;

  /// Opens the sheet (the screenshot is taken first by the app).
  final VoidCallback onSend;
  final VoidCallback? onBack;

  Future<void> _delete(BuildContext context, String id) async {
    FeedbackEntry? entry;
    for (final e in feedback.reports) {
      if (e.id == id) {
        entry = e;
        break;
      }
    }
    if (entry == null) return;
    final names = entry.files;
    final list = names.length == 1
        ? names.first
        : '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';
    final ok = await showConfirm(
      context,
      title: 'Delete this feedback?',
      message:
          '${reportStamp(entry.id)}: ${entry.firstLine}\n'
          '$list ${names.length == 1 ? 'is' : 'are'} deleted from this '
          'computer. This can’t be undone.',
      confirmLabel: 'Delete',
      danger: true,
    );
    if (ok) await feedback.delete(entry.id);
  }

  Map<Type, Action<Intent>> _actions() => {
    SendFeedbackIntent: IntentAction<SendFeedbackIntent>((_, _) => onSend()),
    OpenFeedbackFolderIntent: IntentAction<OpenFeedbackFolderIntent>(
      (_, _) => unawaited(feedback.open()),
    ),
    OpenFeedbackReportIntent: IntentAction<OpenFeedbackReportIntent>(
      (intent, _) => unawaited(feedback.open(intent.id)),
    ),
    CopyFeedbackReportIntent: IntentAction<CopyFeedbackReportIntent>(
      (intent, _) => unawaited(feedback.copyMarkdown(intent.id)),
    ),
    DeleteFeedbackReportIntent: IntentAction<DeleteFeedbackReportIntent>(
      (intent, context) => unawaited(_delete(context, intent.id)),
    ),
  };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: feedback,
    builder: (context, _) {
      final theme = context.bb;
      final compact = sizeClassOf(context).isCompact;
      final reports = feedback.reports;
      final send = PrimaryButton(
        key: const ValueKey('feedback-page-send'),
        label: 'Send feedback',
        size: actionSize(context),
        icon: Ico.messageSquareText,
        intent: const SendFeedbackIntent(),
      );
      final open = SecondaryButton(
        key: const ValueKey('feedback-page-open'),
        label: 'Open folder',
        size: actionSize(context),
        icon: Ico.folderOpen,
        intent: const OpenFeedbackFolderIntent(),
      );
      return Actions(
        actions: _actions(),
        child: SettingsPage(
          title: 'Feedback',
          onBack: onBack,
          backKey: const ValueKey('settings-page-back'),
          children: [
            Text(
              'Reports are plain files, so you or an agent can read them. '
              'Nothing is uploaded.',
              style: ts(
                theme.typeScale.ui,
                theme.muted,
                weight: Weight.regular,
              ),
            ),
            const Gap(Space.xxs),
            Text(
              feedback.location,
              key: const ValueKey('feedback-path'),
              style: ts(
                theme.typeScale.uiSmall,
                theme.muted,
                mono: true,
                weight: Weight.regular,
              ),
            ),
            const Gap(Space.md),
            if (compact) ...[
              // Wraps under itself when the text is large.
              Wrap(
                spacing: Space.sm,
                runSpacing: Space.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [send, open],
              ),
              const Gap(Space.md),
            ],
            Row(
              children: [
                Expanded(
                  child: SettingsHeading(
                    reports.isEmpty
                        ? 'Saved reports'
                        : 'Saved on this computer, ${reports.length}',
                  ),
                ),
                if (!compact) ...[open, const Gap(Space.sm), send],
              ],
            ),
            const Gap(Space.sm),
            if (reports.isEmpty)
              _Empty(compact: compact)
            else
              GroupCard(
                children: [
                  for (final entry in reports)
                    _ReportRow(
                      key: ValueKey('feedback-row-${entry.id}'),
                      entry: entry,
                      feedback: feedback,
                      compact: compact,
                    ),
                ],
              ),
          ],
        ),
      );
    },
  );
}

class _Empty extends StatelessWidget {
  const _Empty({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = context.bb;
    return DecoratedBox(
      key: const ValueKey('feedback-empty'),
      decoration: BoxDecoration(
        color: theme.surface2,
        border: Border.all(color: theme.seam),
        borderRadius: BorderRadius.circular(Radii.lg),
      ),
      child: Padding(
        padding: const EdgeInsets.all(Space.xl),
        child: Column(
          children: [
            Icon20(
              Ico.messageSquareText,
              size: IconSize.xxl,
              color: theme.faint,
            ),
            const Gap(Space.sm),
            Text(
              'No feedback saved',
              style: ts(theme.typeScale.body, theme.ink, weight: Weight.strong),
            ),
            const Gap(Space.xxs),
            Text(
              'Send feedback saves a report on this computer: your text, a '
              'screenshot and diagnostics. Press Ctrl+Shift+F in any window.',
              textAlign: TextAlign.center,
              style: ts(
                theme.typeScale.ui,
                theme.muted,
                weight: Weight.regular,
              ),
            ),
            const Gap(Space.md),
            PrimaryButton(
              key: const ValueKey('feedback-empty-send'),
              label: 'Send feedback',
              size: actionSize(context),
              icon: Ico.messageSquareText,
              intent: const SendFeedbackIntent(),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReportRow extends StatelessWidget {
  const _ReportRow({
    super.key,
    required this.entry,
    required this.feedback,
    required this.compact,
  });

  final FeedbackEntry entry;
  final FeedbackController feedback;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = context.bb;
    final copied = feedback.copiedId == entry.id;
    Widget indicator(Ico glyph, String label) => Padding(
      padding: const EdgeInsets.only(left: Space.md),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon20(glyph, size: IconSize.xs, color: theme.muted),
          const Gap(Space.xxs),
          Text(
            label,
            style: ts(
              theme.typeScale.uiSmall,
              theme.muted,
              weight: Weight.regular,
            ),
          ),
        ],
      ),
    );
    final meta = Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          reportStamp(entry.id),
          style: ts(
            theme.typeScale.uiSmall,
            theme.muted,
            mono: true,
            weight: Weight.regular,
          ),
        ),
        if (entry.hasScreenshot) indicator(Ico.image, 'Screenshot'),
        if (entry.hasChat) indicator(Ico.messagesSquare, 'Chat'),
        if (copied)
          Padding(
            padding: const EdgeInsets.only(left: Space.md),
            child: Semantics(
              liveRegion: true,
              child: Text(
                'Copied as Markdown',
                style: ts(
                  theme.typeScale.uiSmall,
                  theme.muted,
                  weight: Weight.regular,
                ),
              ),
            ),
          ),
      ],
    );
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        meta,
        const Gap(Space.hair),
        Text(
          entry.firstLine,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: ts(theme.typeScale.ui, theme.ink),
        ),
      ],
    );
    final actions = compact
        ? [
            TextBtn(
              'Open folder',
              key: ValueKey('feedback-open-${entry.id}'),
              size: actionSize(context),
              icon: Ico.folderOpen,
              intent: OpenFeedbackReportIntent(entry.id),
            ),
            TextBtn(
              copied ? 'Copied' : 'Copy as Markdown',
              key: ValueKey('feedback-copy-${entry.id}'),
              size: actionSize(context),
              icon: copied ? Ico.check : Ico.copy,
              intent: CopyFeedbackReportIntent(entry.id),
            ),
            TextBtn(
              'Delete',
              key: ValueKey('feedback-delete-${entry.id}'),
              size: actionSize(context),
              icon: Ico.trash,
              intent: DeleteFeedbackReportIntent(entry.id),
            ),
          ]
        : [
            IconBtn(
              Ico.folderOpen,
              key: ValueKey('feedback-open-${entry.id}'),
              size: actionSize(context),
              glyph: IconSize.md,
              semanticLabel: 'Open folder',
              tooltip: 'Open folder',
              intent: OpenFeedbackReportIntent(entry.id),
            ),
            IconBtn(
              copied ? Ico.check : Ico.copy,
              key: ValueKey('feedback-copy-${entry.id}'),
              size: actionSize(context),
              glyph: IconSize.md,
              semanticLabel: copied ? 'Copied' : 'Copy as Markdown',
              tooltip: copied ? 'Copied' : 'Copy as Markdown',
              intent: CopyFeedbackReportIntent(entry.id),
            ),
            IconBtn(
              Ico.trash,
              key: ValueKey('feedback-delete-${entry.id}'),
              size: actionSize(context),
              glyph: IconSize.md,
              semanticLabel: 'Delete',
              tooltip: 'Delete',
              intent: DeleteFeedbackReportIntent(entry.id),
            ),
          ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Space.md,
        Space.sm,
        Space.sm,
        Space.sm,
      ),
      child: compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                text,
                const Gap(Space.xxs),
                Wrap(children: actions),
              ],
            )
          : Row(
              children: [
                Expanded(child: text),
                const Gap(Space.sm),
                ...actions,
              ],
            ),
    );
  }
}
