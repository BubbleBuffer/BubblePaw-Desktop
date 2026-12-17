// About: updates for BubblePaw (channel, automatic check, Check now), the
// versions in use (Core is embedded in the app) and the way to the open source
// licences.

import 'dart:async';

import 'package:agent_kit/agent_kit.dart';
import 'package:agent_kit_bubblepaw/agent_kit_bubblepaw.dart'
    show BubblePawBackend;
import 'package:bb_ui/bb_ui.dart';
import 'package:flutter/widgets.dart';

import '../app_tokens.dart';
import '../feedback/feedback_controller.dart';
import '../host_controller.dart';
import '../platform/releases.dart';
import '../preferences.dart';
import '../updates/update_controller.dart';
import '../versions.dart';
import 'action_widgets.dart';
import 'settings_intents.dart';
import 'settings_widgets.dart';

/// `today, 09:14`, `yesterday, 21:02` or `2026-10-27 09:14`.
String formatChecked(DateTime when, DateTime now) {
  final local = when.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  final time = '${two(local.hour)}:${two(local.minute)}';
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(local.year, local.month, local.day);
  final days = today.difference(day).inDays;
  if (days == 0) return 'today, $time';
  if (days == 1) return 'yesterday, $time';
  return '${local.year}-${two(local.month)}-${two(local.day)} $time';
}

class AboutPage extends StatefulWidget {
  const AboutPage({
    super.key,
    required this.controller,
    required this.services,
    required this.feedback,
    required this.onSendFeedback,
    required this.onViewFeedback,
    required this.onLicences,
    this.onBack,
    this.now,
    this.phone = false,
  });

  final HostController controller;
  final PlatformServices services;
  final FeedbackController feedback;
  final VoidCallback onSendFeedback;
  final VoidCallback onViewFeedback;
  final VoidCallback onLicences;
  final VoidCallback? onBack;

  /// The phone has no updater, no Core of its own and no Feedback page: it
  /// shows the versions and the licences.
  final bool phone;

  /// The clock "Last checked" is read against; the wall clock when null.
  final DateTime Function()? now;

  @override
  State<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends State<AboutPage> {
  HostController get _host => widget.controller;
  UpdateController get _updates => _host.updates;

  @override
  void initState() {
    super.initState();
    _host.addListener(_changed);
  }

  @override
  void dispose() {
    _host.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  /// The BubblePaw row's status line.
  String _statusLine(UpdatePhase phase, UpdateManifest? offered) {
    final version = offered?.version;
    return switch (phase) {
      UpdateChecking() => 'Checking GitHub releases…',
      UpdateDownloading(:final fraction) =>
        'Downloading $version, ${(fraction * 100).round()}%.',
      UpdateReady() =>
        _updates.canInstall
            ? '$version is ready to install.'
            : '$version is downloaded.',
      UpdateFailed() => 'Latest version $version. The download failed.',
      UpdateAvailable() => 'Latest version $version.',
      UpdateIdle() =>
        _updates.checkError != null
            ? 'Could not check. ${_updates.checkError}'
            : _updates.upToDate
            ? 'Up to date.'
            : 'Latest version not checked.',
    };
  }

  /// The commands both layouts send.
  Map<Type, Action<Intent>> _actions() => {
    SetAutomaticUpdatesIntent: IntentAction<SetAutomaticUpdatesIntent>(
      (i, _) => unawaited(_updates.setAutomatic(i.on)),
    ),
    OpenLicencesIntent: IntentAction<OpenLicencesIntent>(
      (_, _) => widget.onLicences(),
    ),
    SendFeedbackIntent: IntentAction<SendFeedbackIntent>(
      (_, _) => widget.onSendFeedback(),
    ),
    ViewFeedbackIntent: IntentAction<ViewFeedbackIntent>(
      (_, _) => widget.onViewFeedback(),
    ),
    ReviewUpdateIntent: IntentAction<ReviewUpdateIntent>(
      (_, _) => _updates.review(),
    ),
    CheckForUpdatesIntent: IntentAction<CheckForUpdatesIntent>(
      (_, _) => unawaited(_updates.check()),
      enabled: (_) => _updates.phase is! UpdateChecking,
    ),
  };

  Widget _phonePage(BuildContext context) {
    return Actions(
      actions: _actions(),
      child: SettingsPage(
        title: 'About',
        onBack: widget.onBack,
        backKey: const ValueKey('settings-page-back'),
        children: [
          const SettingsHeading('Versions'),
          GroupCard(
            children: [
              _Version('Agent kit', kitVersion),
              _Version('Protocol', BubblePawBackend.protocolVersion),
            ],
          ),
          const SettingsHeading('Licences', top: Space.xl),
          SettingsRow(
            label: 'Open source licences',
            trailing: OutlineButton(
              key: const ValueKey('about-licences'),
              label: 'View',
              icon: Ico.chevronRight,
              intent: const OpenLicencesIntent(),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.phone) return _phonePage(context);
    final prefs = _host.prefs;
    final phase = _updates.phase;
    final checking = phase is UpdateChecking;
    final offered = _updates.offered;
    final available =
        phase is UpdateAvailable ||
        phase is UpdateDownloading ||
        phase is UpdateReady ||
        phase is UpdateFailed;
    final last = prefs.lastUpdateCheck;
    final lastText = checking
        ? 'Checking now'
        : last == null
        ? 'Not checked yet'
        : formatChecked(last, widget.now?.call() ?? DateTime.now());
    final status = _statusLine(phase, offered);
    final coreVersion = _host.hostVersion;
    return Actions(
      actions: _actions(),
      child: SettingsPage(
        title: 'About',
        onBack: widget.onBack,
        backKey: const ValueKey('settings-page-back'),
        children: [
          const SettingsHeading('Updates'),
          SettingsRow(
            label: 'Check for updates automatically',
            description:
                'Looks at GitHub releases when BubblePaw starts, at most once '
                'a day.',
            trailing: Toggle(
              key: const ValueKey('toggle-auto-update'),
              value: prefs.checkUpdates,
              intent: SetAutomaticUpdatesIntent.new,
              label: prefs.checkUpdates ? 'On' : 'Off',
              semanticLabel: 'Check for updates automatically',
            ),
          ),
          SettingsRow(
            label: 'BubblePaw $buildVersion',
            description: status,
            trailing: Wrap(
              spacing: Space.sm,
              runSpacing: Space.sm,
              alignment: WrapAlignment.end,
              children: [
                if (available)
                  PrimaryButton(
                    key: const ValueKey('update-review'),
                    label: 'Review update',
                    intent: const ReviewUpdateIntent(),
                    size: actionSize(context),
                  ),
                SecondaryButton(
                  key: const ValueKey('update-check'),
                  label: 'Check for updates',
                  intent: const CheckForUpdatesIntent(),
                  size: actionSize(context),
                  icon: Ico.refresh,
                ),
              ],
            ),
          ),
          SettingsRow(
            label: 'Channel',
            description: prefs.updateChannel == UpdateChannel.stable
                ? 'Stable releases.'
                : 'Prerelease builds from main.',
            trailing: SegmentedChoice<UpdateChannel>(
              idPrefix: 'channel',
              options: UpdateChannel.values,
              value: prefs.updateChannel,
              labelOf: (c) => c == UpdateChannel.stable ? 'Stable' : 'Nightly',
              onChanged: (c) => unawaited(_updates.setChannel(c)),
            ),
          ),
          if (prefs.updateChannel == UpdateChannel.nightly) ...[
            const Gap(Space.xxs),
            const NoticeBox(
              key: ValueKey('nightly-notice'),
              tone: NoticeTone.info,
              child: Text(
                'Nightly builds are prereleases built from main. You get '
                'changes sooner, and they can have bugs. Switching back to '
                'Stable installs the next stable release. It does not '
                'downgrade.',
              ),
            ),
            const Gap(Space.sm),
          ],
          KeyedSubtree(
            key: const ValueKey('update-core'),
            child: SettingsRow(
              label: coreVersion == null ? 'Core' : 'Core $coreVersion',
              description: 'Bundled with BubblePaw. It updates with the app.',
              trailing: null,
            ),
          ),
          SettingsRow(
            label: 'Last checked',
            description: lastText,
            trailing: null,
          ),
          const Gap(Space.xxs),
          const SettingsHeading('Versions', top: Space.xl),
          GroupCard(
            children: [
              _Version('BubblePaw', buildVersion),
              _Version('Agent kit', kitVersion),
              _Version('Core', _host.hostVersion ?? 'Not running'),
              _Version('Protocol', BubblePawBackend.protocolVersion),
            ],
          ),
          const SettingsHeading('Help', top: Space.xl),
          SettingsRow(
            label: 'Send feedback',
            description:
                'Saves what you write, a screenshot and diagnostics on this '
                'computer. Nothing is sent. Shortcut: Ctrl+Shift+F',
            trailing: PrimaryButton(
              key: const ValueKey('about-feedback'),
              label: 'Send feedback',
              size: ControlSize.lg,
              intent: const SendFeedbackIntent(),
            ),
          ),
          ListenableBuilder(
            listenable: widget.feedback,
            builder: (context, _) {
              final n = widget.feedback.reports.length;
              return SettingsRow(
                label: 'Saved feedback',
                description: n == 0
                    ? 'No reports saved.'
                    : n == 1
                    ? '1 report saved.'
                    : '$n reports saved.',
                trailing: OutlineButton(
                  key: const ValueKey('about-feedback-view'),
                  label: 'View',
                  intent: const ViewFeedbackIntent(),
                ),
              );
            },
          ),
          const SettingsHeading('Licences', top: Space.xl),
          SettingsRow(
            label: 'Open source licences',
            description:
                'Packages, crates, fonts and icons bundled with this app.',
            trailing: OutlineButton(
              key: const ValueKey('about-licences'),
              label: 'View',
              icon: Ico.chevronRight,
              intent: const OpenLicencesIntent(),
            ),
          ),
        ],
      ),
    );
  }
}

class _Version extends StatelessWidget {
  const _Version(this.name, this.value);

  final String name;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = context.bb;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.md,
        vertical: Space.sm,
      ),
      child: Row(
        children: [
          SizedBox(
            width: SettingsSizes.versionLabel,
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
              key: ValueKey('version-$name'),
              style: ts(
                theme.typeScale.ui,
                theme.ink,
                mono: true,
                weight: Weight.regular,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
