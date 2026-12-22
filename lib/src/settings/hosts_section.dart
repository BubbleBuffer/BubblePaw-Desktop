// "Hosts you can open" in Remote access: the saved hosts with whether each
// answers, "Add a host" (the pairing link, the number to compare, done) and
// "Remove".

import 'dart:async';

import 'package:bb_ui/chat.dart' hide NoticeTone;
import 'package:bb_ui/bb_ui.dart';
import 'package:flutter/widgets.dart';

import '../app_tokens.dart';
import '../remote/host_links.dart';
import '../remote/hosts_controller.dart';
import '../remote/link_scanner.dart';
import '../remote/remote_controller.dart' show lastSeenText;
import 'action_widgets.dart';
import 'remote_dialog_intents.dart';
import 'remote_dialogs.dart';
import 'settings_widgets.dart';
import 'text_box.dart';

/// "Relay" or "Cloudflare Tunnel": how a host is reached.
String viaName(HostVia via) =>
    via == HostVia.relay ? 'Relay' : 'Cloudflare Tunnel';

class HostsSection extends StatefulWidget {
  const HostsSection({
    super.key,
    required this.hosts,
    required this.deviceName,
    this.openAtStart = false,
    this.onOpened,
    this.now,
  });

  final HostsController hosts;

  /// What this device calls itself to a host it pairs with.
  final String deviceName;

  /// The add dialog opens as soon as the section shows.
  final bool openAtStart;

  /// Called once the dialog the section opened at the start is on screen.
  final VoidCallback? onOpened;

  /// The clock the last connection is measured against.
  final DateTime Function()? now;

  @override
  State<HostsSection> createState() => _HostsSectionState();
}

class _HostsSectionState extends State<HostsSection> {
  @override
  void initState() {
    super.initState();
    widget.hosts.addListener(_changed);
    if (widget.hosts.loaded) unawaited(widget.hosts.refreshPresence());
    if (widget.openAtStart) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        widget.onOpened?.call();
        unawaited(_add());
      });
    }
  }

  @override
  void didUpdateWidget(HostsSection old) {
    super.didUpdateWidget(old);
    if (old.hosts != widget.hosts) {
      old.hosts.removeListener(_changed);
      widget.hosts.addListener(_changed);
    }
  }

  @override
  void dispose() {
    widget.hosts.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _add() => showAddHostDialog(
    context,
    hosts: widget.hosts,
    deviceName: widget.deviceName,
  );

  Future<void> _confirmRemove(SavedHostEntry host) async {
    final sure = await showConfirm(
      context,
      title: 'Remove ${host.label}?',
      message:
          'This device forgets ${host.label}. Its chats stay on that host. '
          'To open it again, add the host with a new code.',
      confirmLabel: 'Remove ${host.label}',
      danger: true,
    );
    if (sure) await widget.hosts.forget(host.id);
  }

  Widget _remove(BuildContext context, SavedHostEntry h) => TextBtn(
    'Remove',
    key: ValueKey('host-remove-${h.id}'),
    size: actionSize(context),
    intent: RemoveHostIntent(h.id),
  );

  @override
  Widget build(BuildContext context) {
    final theme = context.bb;
    final hosts = widget.hosts;
    final now = (widget.now ?? DateTime.now)();
    return Actions(
      actions: {
        OpenAddHostDialogIntent: IntentAction<OpenAddHostDialogIntent>(
          (_, _) => unawaited(_add()),
        ),
        ReloadHostsIntent: IntentAction<ReloadHostsIntent>(
          (_, _) => unawaited(hosts.load()),
        ),
        RemoveHostIntent: IntentAction<RemoveHostIntent>((i, _) {
          for (final host in hosts.hosts) {
            if (host.id == i.id) {
              unawaited(_confirmRemove(host));
              break;
            }
          }
        }),
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    'Hosts you can open',
                    style: ts(
                      theme.typeScale.h2,
                      theme.ink,
                      weight: Weight.strong,
                    ),
                  ),
                ),
              ),
              SecondaryButton(
                key: const ValueKey('hosts-add'),
                label: 'Add a host',
                size: actionSize(context),
                icon: Ico.plus,
                intent: const OpenAddHostDialogIntent(),
              ),
            ],
          ),
          const Gap(Space.md),
          if (hosts.error != null)
            NoticeBox(
              key: const ValueKey('hosts-error'),
              tone: NoticeTone.danger,
              trailing: SecondaryButton(
                key: const ValueKey('hosts-retry'),
                label: 'Try again',
                size: actionSize(context),
                icon: Ico.refresh,
                intent: const ReloadHostsIntent(),
              ),
              child: Text(hosts.error!),
            )
          else if (!hosts.loaded)
            Text(
              'Loading hosts…',
              key: const ValueKey('hosts-loading'),
              style: ts(
                theme.typeScale.ui,
                theme.muted,
                weight: Weight.regular,
              ),
            )
          else if (hosts.hosts.isEmpty)
            Text(
              context.touch ? 'No hosts yet.' : 'No hosts yet. Add a host to open its chats from this device.',
              key: const ValueKey('hosts-empty'),
              style: ts(
                theme.typeScale.ui,
                theme.muted,
                weight: Weight.regular,
              ),
            )
          else
            for (final h in hosts.hosts)
              Padding(
                key: ValueKey('host-${h.id}'),
                padding: const EdgeInsets.symmetric(vertical: Space.sm),
                child: Row(
                  children: [
                    Icon20(Ico.monitor, size: IconSize.md, color: theme.muted),
                    const Gap(Space.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            h.label,
                            style: ts(theme.typeScale.ui, theme.ink),
                          ),
                          Text.rich(
                            TextSpan(
                              style: ts(
                                theme.typeScale.uiSmall,
                                theme.muted,
                                weight: Weight.regular,
                              ),
                              children: [
                                TextSpan(
                                  text: h.id,
                                  style: ts(
                                    theme.typeScale.uiSmall,
                                    theme.muted,
                                    mono: true,
                                    weight: Weight.regular,
                                  ),
                                ),
                                TextSpan(
                                  text:
                                      // One line each at phone width.
                                      '${context.touch ? '\n' : ' · '}'
                                      '${[viaName(h.via), if (h.lastConnected != null) lastSeenText(now, h.lastConnected).replaceFirst('Last seen', 'Opened')].join(' · ')}',
                                ),
                              ],
                            ),
                            key: ValueKey('host-id-line-${h.id}'),
                          ),
                        ],
                      ),
                    ),
                    const Gap(Space.sm),
                    if (context.touch)
                      // Side by side they leave the ID no room.
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          _presence(hosts.presenceOf(h.id)),
                          _remove(context, h),
                        ],
                      )
                    else ...[
                      _presence(hosts.presenceOf(h.id)),
                      const Gap(Space.xxs),
                      _remove(context, h),
                    ],
                  ],
                ),
              ),
          // The confirmation of Remove says the same.
          if (!context.touch) ...[
            const Gap(Space.md),
            Text(
              'Removing a host deletes its pairing from this device. The host '
              'keeps your device in its list until it is revoked there.',
              style: ts(
                theme.typeScale.uiSmall,
                theme.muted,
                weight: Weight.regular,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _presence(HostPresenceKind? kind) => switch (kind) {
    HostPresenceKind.online => const StatusPill(
      'Online',
      key: ValueKey('host-presence'),
      kind: StatusKind.positive,
    ),
    HostPresenceKind.offline => const StatusPill(
      'Offline',
      key: ValueKey('host-presence'),
    ),
    HostPresenceKind.unknown => const StatusPill(
      'Not checked',
      key: ValueKey('host-presence'),
    ),
    null => const StatusPill('Checking', key: ValueKey('host-presence')),
  };
}

/// "Add a host". Resolves when the dialog closes. A phone gets a full screen
/// in place of the dialog.
Future<void> showAddHostDialog(
  BuildContext context, {
  required HostsController hosts,
  required String deviceName,
}) async {
  final flow = AddHostFlow(
    links: hosts.links,
    deviceName: deviceName,
    onAdded: hosts.added,
  );
  try {
    if (context.touch) {
      await pushScreen<void>(
        context,
        (_) => AddHostDialog(flow: flow),
        name: 'add-host',
      );
    } else {
      await showModalPanel<void>(
        context,
        (_) => AdaptiveLayout(builder: (_, _) => AddHostDialog(flow: flow)),
        width: Panels.addHost.width,
        height: Panels.addHost.height,
        shrink: true,
      );
    }
  } finally {
    await flow.cancel();
    flow.dispose();
  }
}

class AddHostDialog extends StatefulWidget {
  const AddHostDialog({super.key, required this.flow});

  final AddHostFlow flow;

  @override
  State<AddHostDialog> createState() => _AddHostDialogState();
}

class _AddHostDialogState extends State<AddHostDialog> {
  final _link = TextEditingController();

  AddHostFlow get _flow => widget.flow;

  @override
  void initState() {
    super.initState();
    _link.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    final scan = linkScanner;
    if (scan == null) return;
    final text = await scan(context);
    if (!mounted || text == null || text.trim().isEmpty) return;
    // The scanned text goes straight to the host: it is not for reading, so
    // the paste field does not show it.
    await _flow.connect(text);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _flow,
    builder: (context, _) => Actions(
      actions: {
        ScanHostCodeIntent: IntentAction<ScanHostCodeIntent>(
          (_, _) => unawaited(_scan()),
          enabled: (_) => !_flow.busy,
        ),
        ConnectHostIntent: IntentAction<ConnectHostIntent>(
          (_, _) => unawaited(_flow.connect(_link.text)),
          enabled: (_) => _link.text.trim().isNotEmpty && !_flow.busy,
        ),
        CancelAddHostIntent: IntentAction<CancelAddHostIntent>(
          (_, _) => unawaited(_flow.cancel()),
        ),
        CloseAddHostIntent: IntentAction<CloseAddHostIntent>(
          (_, context) => Navigator.of(context).maybePop(),
        ),
      },
      child: switch (_flow.step) {
        AddHostStep.enter => _enter(context),
        AddHostStep.compare => _compare(context),
        AddHostStep.added => _added(context),
      },
    ),
  );

  /// The dialog on a computer; on a phone a full screen with the actions
  /// stacked under the body.
  Widget _frame(
    BuildContext context, {
    required String title,
    String step = '',
    required List<Widget> body,
    required List<Widget> actions,
    Widget? leading,
  }) {
    if (!context.touch) {
      return DialogFrame(
        title: title,
        step: step,
        body: body,
        footer: dialogFooter(actions, leading: leading),
      );
    }
    return ScreenScaffold(
      title: title,
      body: Padding(
        // The keyboard covers the bottom of the screen.
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(Space.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: body,
                ),
              ),
            ),
            if (actions.isNotEmpty || leading != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  Space.lg,
                  Space.sm,
                  Space.lg,
                  Space.lg,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: Space.sm,
                  children: [?leading, ...actions],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _enter(BuildContext context) {
    final theme = context.bb;
    final touch = context.touch;
    final scanner = linkScanner != null;
    final connect = touch && scanner
        ? SecondaryButton(
            key: const ValueKey('add-host-connect'),
            label: 'Connect',
            size: actionSize(context),
            expand: true,
            intent: const ConnectHostIntent(),
          )
        : PrimaryButton(
            key: const ValueKey('add-host-connect'),
            label: 'Connect',
            size: actionSize(context),
            expand: touch,
            intent: const ConnectHostIntent(),
          );
    final busy = Row(
      children: [
        Icon20(Ico.loader, size: IconSize.sm, color: theme.muted),
        const Gap(Space.xs),
        // The buttons leave little room on a phone.
        Flexible(
          child: Text(
            'Connecting to the host',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: ts(
              theme.typeScale.uiSmall,
              theme.muted,
              weight: Weight.regular,
            ),
          ),
        ),
      ],
    );
    return _frame(
      context,
      title: 'Add a host',
      step: 'Step 1 of 2',
      body: [
        if (scanner) ...[
          PrimaryButton(
            key: const ValueKey('add-host-scan'),
            label: 'Scan QR code',
            size: actionSize(context),
            expand: touch,
            icon: Ico.scanLine,
            intent: const ScanHostCodeIntent(),
          ),
          if (touch)
            const Gap(Space.xl)
          else
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.md),
              child: Center(
                child: Text(
                  'or paste the pairing link',
                  style: ts(
                    theme.typeScale.uiSmall,
                    theme.muted,
                    weight: Weight.regular,
                  ),
                ),
              ),
            ),
        ] else if (!touch)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.md),
            child: Text(
              'Paste the pairing link shown by the host.',
              style: ts(theme.typeScale.ui, theme.ink),
            ),
          ),
        LabeledField(
          label: touch
              ? (scanner ? 'Or paste the link' : 'Pairing link')
              : 'Pairing link from the host',
          // The steps are on the host's own screen.
          hint: touch
              ? null
              : 'On the host: Settings, Remote access, Share this host, Pair '
                    'a device, Copy pairing link.',
          error: touch ? '' : _flow.error ?? '',
          bottom: 0,
          child: TextBox(
            controller: _link,
            fieldKey: const ValueKey('add-host-link'),
            label: 'Pairing link from the host',
            placeholder: 'Pairing link',
            mono: true,
            invalid: _flow.error != null,
            onSubmitted: (v) => unawaited(_flow.connect(v)),
          ),
        ),
        // On a phone Connect sits right under its field, inside the scroll
        // body, so the keyboard never hides it.
        if (touch) ...[
          const Gap(Space.md),
          connect,
          if (_flow.busy)
            Padding(
              padding: const EdgeInsets.only(top: Space.md),
              child: busy,
            ),
        ],
        // A phone has no room under a field for a red line: the failure is a
        // notice, which stays also when the link was scanned.
        if (touch && _flow.error != null)
          Padding(
            padding: const EdgeInsets.only(top: Space.md),
            child: NoticeBox(
              key: const ValueKey('add-host-error'),
              tone: NoticeTone.danger,
              child: Text(_flow.error!),
            ),
          ),
      ],
      leading: !touch && _flow.busy ? busy : null,
      actions: [
        // The screen of a phone has its back button.
        if (!touch)
          SecondaryButton(
            key: const ValueKey('add-host-cancel'),
            label: 'Cancel',
            size: actionSize(context),
            intent: const CloseAddHostIntent(),
          ),
        if (!touch) connect,
      ],
    );
  }

  Widget _compare(BuildContext context) {
    final theme = context.bb;
    return _frame(
      context,
      title: 'Confirm the number',
      step: 'Step 2 of 2',
      body: [
        Text(
          context.touch
              ? 'Check that the host shows this number.'
              : 'Check that this number is the same on the host. Its owner '
                    'will be asked to confirm.',
          style: ts(theme.typeScale.ui, theme.ink),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.xl),
          child: Center(
            child: Semantics(
              label: 'Number to compare',
              child: Text(
                _spaced(_flow.comparison),
                key: const ValueKey('add-host-number'),
                style: ts(
                  theme.typeScale.display,
                  theme.ink,
                  weight: Weight.strong,
                  mono: true,
                ),
              ),
            ),
          ),
        ),
        Row(
          children: [
            Icon20(Ico.loader, size: IconSize.sm, color: theme.muted),
            const Gap(Space.sm),
            Text(
              'Waiting for the host to confirm.',
              style: ts(
                theme.typeScale.uiSmall,
                theme.muted,
                weight: Weight.regular,
              ),
            ),
          ],
        ),
      ],
      actions: [
        SecondaryButton(
          key: const ValueKey('add-host-back'),
          label: 'Cancel',
          size: actionSize(context),
          expand: context.touch,
          intent: const CancelAddHostIntent(),
        ),
      ],
    );
  }

  Widget _added(BuildContext context) {
    final host = _flow.added!;
    return _frame(
      context,
      title: 'Add a host',
      body: [
        NoticeBox(
          key: const ValueKey('add-host-added'),
          tone: NoticeTone.good,
          child: Text(
            '${host.label} was added. You can open its chats from the menu.',
          ),
        ),
        const Gap(Space.md),
        GroupCard(
          children: [
            SettingsKeyValueRow('Host', host.label, mono: false),
            SettingsKeyValueRow('Address type', viaName(host.via), mono: false),
            if (host.profile.isNotEmpty)
              SettingsKeyValueRow(
                'Your permissions',
                profileName(host.profile),
                mono: false,
              ),
          ],
        ),
      ],
      actions: [
        PrimaryButton(
          key: const ValueKey('add-host-done'),
          label: 'Done',
          size: actionSize(context),
          expand: context.touch,
          intent: const CloseAddHostIntent(),
        ),
      ],
    );
  }
}

String _spaced(String digits) => digits.length == 6
    ? '${digits.substring(0, 3)} ${digits.substring(3)}'
    : digits;
