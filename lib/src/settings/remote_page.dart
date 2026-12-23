// Settings > Remote access: this device, sharing this host (how devices reach
// it, status, cloudflared), and the devices paired with it. The device key has
// its own sub-page.

import 'dart:async';

import 'package:bb_ui/chat.dart' hide NoticeTone;
import 'package:bb_ui/bb_ui.dart';
import 'package:flutter/widgets.dart';

import '../app_tokens.dart';
import '../platform/releases.dart';
import '../remote/hosts_controller.dart';
import '../remote/remote_access.dart';
import '../remote/remote_controller.dart';
import 'action_widgets.dart';
import 'device_key_page.dart';
import 'hosts_section.dart';
import 'remote_dialogs.dart';
import 'settings_intents.dart';
import 'settings_widgets.dart';
import 'text_box.dart';

class RemotePage extends StatefulWidget {
  const RemotePage({
    super.key,
    required this.remote,
    required this.services,
    this.onBack,
    this.hosts,
    this.deviceName = '',
    this.addHostPending = false,
    this.onAddHostHandled,
    this.phone = false,
  });

  /// The hosts this device can open; null when there is no such side.
  final HostsController? hosts;

  /// What this device calls itself to a host it pairs with.
  final String deviceName;

  /// "Add a host" was chosen in the host switcher: the page opens on the
  /// hosts and the add dialog.
  final bool addHostPending;
  final VoidCallback? onAddHostHandled;

  /// The phone has no host to share: the page is the device and the hosts.
  final bool phone;

  /// Null while there is no host to share (not started, or stopped).
  final RemoteController? remote;
  final PlatformServices services;
  final VoidCallback? onBack;

  @override
  State<RemotePage> createState() => _RemotePageState();
}

class _RemotePageState extends State<RemotePage> {
  final _name = TextEditingController();
  final _relay = TextEditingController();
  final _hostname = TextEditingController();
  final _token = TextEditingController();
  String? _zone;
  bool _key = false;
  bool _synced = false;
  late bool _hostsTab = widget.addHostPending;

  // The phone shows a short fingerprint until it is asked for the whole.
  bool _fingerprintOpen = false;

  RemoteController? get _r => widget.remote;

  @override
  void initState() {
    super.initState();
    _r?.addListener(_changed);
    _token.addListener(() => setState(() {}));
    _sync();
  }

  @override
  void didUpdateWidget(RemotePage old) {
    super.didUpdateWidget(old);
    if (old.remote != widget.remote) {
      old.remote?.removeListener(_changed);
      widget.remote?.addListener(_changed);
      _synced = false;
      _sync();
    }
  }

  @override
  void dispose() {
    _r?.removeListener(_changed);
    _name.dispose();
    _relay.dispose();
    _hostname.dispose();
    _token.dispose();
    super.dispose();
  }

  void _changed() {
    _sync();
    if (mounted) setState(() {});
  }

  /// Fills the fields from the loaded settings once.
  void _sync() {
    final r = _r;
    final config = r?.config;
    if (r == null || config == null || _synced) return;
    _synced = true;
    _name.text = r.deviceName;
    _relay.text = config.relay;
    final zones = r.cloudflare?.zones ?? const <String>[];
    final full = config.hostname;
    _zone =
        zones.where((z) => full.endsWith('.$z')).firstOrNull ??
        (zones.isEmpty ? null : zones.first);
    final zone = _zone;
    _hostname.text = zone != null && full.endsWith('.$zone')
        ? full.substring(0, full.length - zone.length - 1)
        : full;
  }

  String get _reachLabel =>
      _r?.mode == ShareMode.relay ? 'Relay' : 'Cloudflare Tunnel';

  Map<Type, Action<Intent>> _actions(RemoteController r) => {
    RetryRemoteLoadIntent: IntentAction<RetryRemoteLoadIntent>(
      (_, _) => unawaited(r.load()),
    ),
    ManageDeviceKeyIntent: IntentAction<ManageDeviceKeyIntent>(
      (_, _) => setState(() => _key = true),
    ),
    CopyRemoteDeviceIdIntent: IntentAction<CopyRemoteDeviceIdIntent>(
      (intent, _) => unawaited(widget.services.copy(intent.id)),
    ),
    ToggleFingerprintIntent: IntentAction<ToggleFingerprintIntent>(
      (_, _) => setState(() => _fingerprintOpen = !_fingerprintOpen),
    ),
    SetSharingIntent: IntentAction<SetSharingIntent>(
      (intent, _) => unawaited(r.setEnabled(intent.on)),
      enabled: (_) => !r.busy,
    ),
    SetShareAtStartIntent: IntentAction<SetShareAtStartIntent>(
      (intent, _) => unawaited(r.setShareAtStart(intent.on)),
      enabled: (_) => r.mode != ShareMode.quick,
    ),
    CancelCloudflareSignInIntent: IntentAction<CancelCloudflareSignInIntent>(
      (_, _) => unawaited(r.cancelSignIn()),
    ),
    SignOutCloudflareIntent: IntentAction<SignOutCloudflareIntent>(
      (_, _) => unawaited(r.signOut()),
    ),
    SaveCloudflareTokenIntent: IntentAction<SaveCloudflareTokenIntent>(
      (_, _) => unawaited(_saveToken(r)),
      enabled: (_) => _token.text.trim().isNotEmpty && !r.tokenBusy,
    ),
    CancelCloudflareTokenIntent: IntentAction<CancelCloudflareTokenIntent>((
      _,
      _,
    ) {
      _token.clear();
      r.openToken(false);
    }),
    SignInCloudflareIntent: IntentAction<SignInCloudflareIntent>(
      (_, _) => unawaited(r.signInWithBrowser(widget.services.open)),
    ),
    UseCloudflareTokenIntent: IntentAction<UseCloudflareTokenIntent>(
      (_, _) => r.openToken(true),
    ),
    StartSharingAgainIntent: IntentAction<StartSharingAgainIntent>(
      (_, _) => unawaited(r.startAgain()),
    ),
    CopyPublicAddressIntent: IntentAction<CopyPublicAddressIntent>(
      (intent, _) => unawaited(widget.services.copy(intent.address)),
    ),
    InstallCloudflaredIntent: IntentAction<InstallCloudflaredIntent>(
      (_, _) => unawaited(r.installCloudflared()),
      enabled: (_) => !r.installing,
    ),
    UpdateCloudflaredIntent: IntentAction<UpdateCloudflaredIntent>(
      (_, _) => unawaited(r.updateCloudflared()),
      enabled: (_) {
        final info = r.cloudflared;
        return info != null && info.updateAvailable && !r.updating;
      },
    ),
    ChooseCloudflaredIntent: IntentAction<ChooseCloudflaredIntent>(
      (_, _) => unawaited(_choose(r)),
      enabled: (_) => !r.choosing,
    ),
    UseManagedCloudflaredIntent: IntentAction<UseManagedCloudflaredIntent>(
      (_, _) => unawaited(r.chooseCloudflared(null)),
      enabled: (_) => !r.choosing,
    ),
    PairDeviceIntent: IntentAction<PairDeviceIntent>(
      (_, context) => unawaited(
        showPairDialog(
          context,
          remote: r,
          reachLabel: _reachLabel,
          onCopy: widget.services.copy,
        ),
      ),
      enabled: (_) => r.wantOn,
    ),
    RevokeDeviceIntent: IntentAction<RevokeDeviceIntent>(
      (intent, context) => unawaited(_revoke(r, intent.id, context)),
    ),
  };

  Widget _withActions(RemoteController r, Widget child) =>
      Actions(actions: _actions(r), child: child);

  @override
  Widget build(BuildContext context) {
    final r = _r;
    if (r == null) {
      return _frame([
        const _NoHost(),
        if (widget.hosts != null) _hostsSection(),
      ]);
    }
    if (_key) {
      return DeviceKeyPage(
        remote: r,
        services: widget.services,
        hostCount: widget.hosts?.hosts.length ?? 0,
        onBack: () {
          // A new key clears the pairings: read the saved hosts again.
          unawaited(widget.hosts?.reload());
          setState(() => _key = false);
        },
      );
    }
    if (r.loadError != null) {
      return _withActions(
        r,
        _frame([
          NoticeBox(
            key: const ValueKey('remote-load-error'),
            tone: NoticeTone.danger,
            trailing: SecondaryButton(
              key: const ValueKey('remote-retry'),
              label: 'Try again',
              intent: const RetryRemoteLoadIntent(),
              size: actionSize(context),
              icon: Ico.refresh,
            ),
            child: const Text('Could not load the remote access settings.'),
          ),
        ]),
      );
    }
    if (!r.loaded) {
      return _frame([
        Row(
          key: const ValueKey('remote-loading'),
          children: [
            Icon20(Ico.loader, size: IconSize.sm, color: context.bb.muted),
            const Gap(Space.sm),
            Text(
              'Loading remote access…',
              style: ts(
                context.bb.typeScale.ui,
                context.bb.muted,
                weight: Weight.regular,
              ),
            ),
          ],
        ),
      ]);
    }
    return _withActions(
      r,
      _frame([
        if (r.error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.lg),
            child: NoticeBox(
              key: const ValueKey('remote-error'),
              tone: NoticeTone.danger,
              child: Text(r.error!),
            ),
          ),
        _deviceSection(r),
        if (widget.hosts != null && !widget.phone)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.xl),
            child: Align(
              alignment: Alignment.centerLeft,
              child: SegmentedChoice<bool>(
                idPrefix: 'remote-tab',
                options: const [false, true],
                value: _hostsTab,
                labelOf: (hosts) =>
                    hosts ? 'Hosts you can open' : 'Share this host',
                onChanged: (hosts) => setState(() => _hostsTab = hosts),
              ),
            ),
          ),
        if ((_hostsTab || widget.phone) && widget.hosts != null)
          _hostsSection()
        else ...[
          _sharingSection(r),
          _reachSection(r),
          _pairedSection(r),
        ],
      ]),
    );
  }

  Widget _hostsSection() => HostsSection(
    hosts: widget.hosts!,
    deviceName: widget.deviceName,
    openAtStart: widget.addHostPending,
    onOpened: widget.onAddHostHandled,
  );

  Widget _frame(List<Widget> children) => SettingsPage(
    title: 'Remote access',
    onBack: widget.onBack,
    backKey: const ValueKey('settings-page-back'),
    children: children,
  );

  // This device.
  Widget _deviceSection(RemoteController r) {
    final key = r.key;
    return _Section(
      title: 'This device',
      action: SecondaryButton(
        key: const ValueKey('remote-manage-key'),
        // The dots say a dialog follows; on a phone they read as cut-off text.
        label: widget.phone ? 'Manage key' : 'Manage key…',
        intent: const ManageDeviceKeyIntent(),
        size: actionSize(context),
        icon: Ico.keyRound,
      ),
      child: GroupCard(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, 0),
            child: LabeledField(
              label: 'Name',
              hint: widget.phone ? null : 'Shown to devices you pair.',
              bottom: Space.md,
              child: TextBox(
                controller: _name,
                fieldKey: const ValueKey('remote-name'),
                label: 'Device name',
                onSubmitted: (v) => unawaited(r.rename(v)),
                onBlur: (v) => unawaited(r.rename(v)),
              ),
            ),
          ),
          SettingsKeyValueRow(
            'Device ID',
            key?.id ?? '',
            valueKey: const ValueKey('remote-device-id'),
            trailing: TextBtn(
              'Copy',
              key: const ValueKey('remote-copy-id'),
              intent: CopyRemoteDeviceIdIntent(key?.id ?? ''),
              size: actionSize(context),
              icon: Ico.copy,
            ),
          ),
          if (widget.phone)
            // Sixty-four characters fill the screen: the ends are enough to
            // recognise it, the rest is one tap away.
            SettingsKeyValueRow(
              'Fingerprint',
              _fingerprintOpen
                  ? key?.fingerprint ?? ''
                  : shortFingerprint(key?.fingerprint ?? ''),
              valueKey: const ValueKey('remote-fingerprint'),
              trailing: TextBtn(
                _fingerprintOpen ? 'Hide' : 'Show',
                key: const ValueKey('remote-fingerprint-toggle'),
                intent: const ToggleFingerprintIntent(),
                size: actionSize(context),
              ),
            )
          else
            SettingsKeyValueRow(
              'Fingerprint',
              key?.fingerprint ?? '',
              valueKey: const ValueKey('remote-fingerprint'),
            ),
        ],
      ),
    );
  }

  // Share this host.
  Widget _sharingSection(RemoteController r) {
    final on = r.wantOn;
    return _Section(
      title: 'Sharing',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SettingsRow(
            label: 'Share this host',
            description: on
                ? 'Paired devices can open chats on this computer while '
                      'BubblePaw is running.'
                : 'Nobody can reach this computer. Paired devices stay paired.',
            trailing: Toggle(
              key: const ValueKey('toggle-share'),
              value: on,
              intent: SetSharingIntent.new,
              label: on ? 'On' : 'Off',
              semanticLabel: 'Share this host',
            ),
          ),
          if (r.sharedElsewhere) ...[
            const Gap(Space.sm),
            NoticeBox(
              key: const ValueKey('remote-other'),
              tone: NoticeTone.info,
              child: Text(_otherText(r.other!)),
            ),
          ],
        ],
      ),
    );
  }

  String _otherText(OtherShare other) {
    final id = other.hostId == null ? '' : ': device ID ${other.hostId}';
    final dir = other.dataDir == null
        ? ''
        : ', data directory ${other.dataDir}';
    return 'Another BubblePaw host on this computer is already shared$id$dir. '
        "Devices paired with it can't open this app's chats.";
  }

  // How devices reach this computer, the status and cloudflared.
  Widget _reachSection(RemoteController r) {
    final theme = context.bb;
    final mode = r.mode;
    final quick = mode == ShareMode.quick;
    return _Section(
      title: 'How devices reach this computer',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ChoiceCard(
            key: const ValueKey('reach-quick'),
            title: 'Cloudflare Tunnel, temporary address',
            description:
                'No account. The address changes each time the host starts, '
                'so paired devices need a new code after a restart.',
            selected: quick,
            onTap: () => unawaited(r.setMode(ShareMode.quick)),
          ),
          ChoiceCard(
            key: const ValueKey('reach-domain'),
            title: 'Cloudflare Tunnel, your domain',
            description:
                'A stable address such as bubblepaw-desk.example.com. Needs a '
                'Cloudflare account with a domain.',
            selected: mode == ShareMode.domain,
            onTap: () => unawaited(r.setMode(ShareMode.domain)),
          ),
          if (mode == ShareMode.domain) _domainPanel(r),
          ChoiceCard(
            key: const ValueKey('reach-relay'),
            title: 'Relay server',
            description: 'Devices meet through a relay server you run.',
            selected: mode == ShareMode.relay,
            onTap: () => unawaited(r.setMode(ShareMode.relay)),
          ),
          if (mode == ShareMode.relay)
            _SubPanel(
              child: LabeledField(
                label: 'Relay address',
                bottom: 0,
                child: TextBox(
                  controller: _relay,
                  fieldKey: const ValueKey('remote-relay'),
                  label: 'Relay address',
                  mono: true,
                  onSubmitted: (v) => unawaited(r.setRelay(v)),
                  onBlur: (v) => unawaited(r.setRelay(v)),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(top: Space.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon20(Ico.shieldCheck, size: IconSize.sm, color: theme.muted),
                const Gap(Space.sm),
                Expanded(
                  child: Text(
                    mode == ShareMode.relay
                        ? 'Traffic is end-to-end encrypted between paired '
                              'devices. The relay sees only encrypted data.'
                        : 'Traffic is end-to-end encrypted between paired '
                              'devices. Cloudflare sees only encrypted data.',
                    key: const ValueKey('remote-consequence'),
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
          const Gap(Space.md),
          SettingsRow(
            label: 'Share automatically when the host starts',
            description: quick
                ? 'Needs a relay server or your own domain. A temporary '
                      'address changes on every start.'
                : 'The host starts sharing as soon as it runs, for example at '
                      'login.',
            trailing: Toggle(
              key: const ValueKey('toggle-share-at-start'),
              value: !quick && r.shareAtStart(),
              intent: SetShareAtStartIntent.new,
              label: !quick && r.shareAtStart() ? 'On' : 'Off',
              semanticLabel: 'Share automatically when the host starts',
            ),
          ),
          const Gap(Space.md),
          _status(r),
        ],
      ),
    );
  }

  // The domain's sign-in, zone and hostname.
  Widget _domainPanel(RemoteController r) {
    final theme = context.bb;
    final cf = r.cloudflare;
    if (r.signingIn) {
      return _SubPanel(
        child: Row(
          key: const ValueKey('cf-waiting'),
          children: [
            Icon20(Ico.loader, size: IconSize.sm, color: theme.muted),
            const Gap(Space.sm),
            Expanded(
              child: Text(
                'Waiting for you to finish signing in in the browser.',
                style: ts(
                  theme.typeScale.uiSmall,
                  theme.muted,
                  weight: Weight.regular,
                ),
              ),
            ),
            TextBtn(
              'Cancel',
              key: const ValueKey('cf-cancel'),
              intent: const CancelCloudflareSignInIntent(),
              size: actionSize(context),
            ),
          ],
        ),
      );
    }
    if (cf != null && cf.signedIn) {
      final zones = cf.zones;
      return _SubPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    cf.account == null
                        ? 'Signed in to Cloudflare'
                        : 'Signed in to Cloudflare as ${cf.account}',
                    key: const ValueKey('cf-signed-in'),
                    style: ts(theme.typeScale.ui, theme.ink),
                  ),
                ),
                if (r.canSignOut)
                  SecondaryButton(
                    key: const ValueKey('cf-sign-out'),
                    label: 'Sign out',
                    intent: const SignOutCloudflareIntent(),
                    size: actionSize(context),
                    icon: Ico.logOut,
                  ),
              ],
            ),
            const Gap(Space.md),
            if (zones.isNotEmpty)
              LabeledField(
                label: 'Zone',
                bottom: Space.md,
                child: SegmentedChoice<String>(
                  idPrefix: 'zone',
                  options: zones,
                  value: _zone ?? zones.first,
                  labelOf: (z) => z,
                  onChanged: (z) {
                    setState(() => _zone = z);
                    unawaited(r.setHostname(_hostname.text, z));
                  },
                ),
              ),
            LabeledField(
              label: 'Hostname',
              bottom: 0,
              hint: _hostname.text.trim().isEmpty || _zone == null
                  ? null
                  : 'Creates a DNS record for '
                        '${_hostname.text.trim()}.$_zone that points at the '
                        'tunnel.',
              error: r.hostnameError ?? '',
              child: TextBox(
                controller: _hostname,
                fieldKey: const ValueKey('remote-hostname'),
                label: 'Hostname',
                mono: true,
                suffix: _zone == null ? null : '.$_zone',
                invalid: r.hostnameError != null,
                onSubmitted: (v) => unawaited(r.setHostname(v, _zone ?? '')),
                onBlur: (v) => unawaited(r.setHostname(v, _zone ?? '')),
              ),
            ),
          ],
        ),
      );
    }
    if (r.tokenOpen) {
      return _SubPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LabeledField(
              label: 'API token',
              hint: 'Needs Cloudflare Tunnel edit and DNS edit for the zone.',
              child: TextBox(
                controller: _token,
                fieldKey: const ValueKey('cf-token'),
                label: 'API token',
                placeholder: 'Cloudflare API token',
                obscure: true,
              ),
            ),
            Row(
              children: [
                PrimaryButton(
                  key: const ValueKey('cf-token-save'),
                  label: 'Save token',
                  intent: const SaveCloudflareTokenIntent(),
                  size: actionSize(context),
                ),
                const Gap(Space.sm),
                SecondaryButton(
                  key: const ValueKey('cf-token-cancel'),
                  label: 'Cancel',
                  intent: const CancelCloudflareTokenIntent(),
                  size: actionSize(context),
                ),
              ],
            ),
          ],
        ),
      );
    }
    return _SubPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Not signed in to Cloudflare. The tunnel cannot start until you '
            'sign in.',
            key: const ValueKey('cf-signed-out'),
            style: ts(
              theme.typeScale.uiSmall,
              theme.muted,
              weight: Weight.regular,
            ),
          ),
          const Gap(Space.sm),
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: [
              PrimaryButton(
                key: const ValueKey('cf-sign-in'),
                label: 'Sign in with Cloudflare',
                intent: const SignInCloudflareIntent(),
                size: actionSize(context),
                icon: Ico.cloud,
              ),
              SecondaryButton(
                key: const ValueKey('cf-use-token'),
                label: 'Use an API token',
                intent: const UseCloudflareTokenIntent(),
                size: actionSize(context),
                icon: Ico.keyRound,
              ),
            ],
          ),
          const Gap(Space.xs),
          Text(
            'Sign in opens your browser.',
            style: ts(
              theme.typeScale.uiSmall,
              theme.muted,
              weight: Weight.regular,
            ),
          ),
        ],
      ),
    );
  }

  String _blockWords(RemoteController r) => switch (r.block) {
    ShareBlock.cloudflaredMissing => 'cloudflared is not installed.',
    ShareBlock.notSignedIn => 'Not signed in to Cloudflare.',
    ShareBlock.noHostname => r.hostnameError ?? 'Enter a hostname.',
    ShareBlock.none => r.failure ?? '',
  };

  Widget _status(RemoteController r) {
    final theme = context.bb;
    final relay = r.mode == ShareMode.relay;
    final state = r.share;
    final (String label, StatusKind kind) = switch (state.status) {
      ShareStatus.online => ('Connected', StatusKind.positive),
      ShareStatus.connecting => ('Starting', StatusKind.attention),
      ShareStatus.offline => ('Stopped', StatusKind.danger),
      ShareStatus.off => ('Stopped', StatusKind.danger),
    };
    final why = !r.wantOn && state.status == ShareStatus.off
        ? 'Sharing is off.'
        : _blockWords(r);
    final canRetry =
        r.wantOn &&
        !r.busy &&
        r.block == ShareBlock.none &&
        state.status != ShareStatus.online &&
        state.status != ShareStatus.connecting;
    final config = r.config;
    final address = state.address;
    final idleAddress = switch (r.mode) {
      ShareMode.quick => 'None. A new address is assigned at the next start.',
      ShareMode.domain =>
        (config?.hostname ?? '').isEmpty
            ? 'None until a hostname is set.'
            : '${config!.hostname} (not reachable)',
      ShareMode.relay => '${config?.relay ?? ''} (not reachable)',
    };
    return GroupCard(
      key: const ValueKey('remote-status'),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Space.md,
            vertical: Space.sm,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: SettingsSizes.factLabel,
                child: Padding(
                  padding: const EdgeInsets.only(top: Space.xxs),
                  child: Text(
                    relay ? 'Relay' : 'Tunnel',
                    style: ts(
                      theme.typeScale.ui,
                      theme.muted,
                      weight: Weight.regular,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    StatusPill(
                      label,
                      key: const ValueKey('remote-pill'),
                      kind: kind,
                    ),
                    if (why.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: Space.xxs),
                        child: Text(
                          why,
                          key: const ValueKey('remote-why'),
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
              if (canRetry) ...[
                const Gap(Space.sm),
                SecondaryButton(
                  key: const ValueKey('remote-start-again'),
                  label: 'Start again',
                  intent: const StartSharingAgainIntent(),
                  size: actionSize(context),
                  icon: Ico.refresh,
                ),
              ],
            ],
          ),
        ),
        if (state.status == ShareStatus.online && address != null)
          SettingsKeyValueRow(
            'Public address',
            address,
            valueKey: const ValueKey('remote-address'),
            trailing: TextBtn(
              'Copy',
              key: const ValueKey('remote-copy-address'),
              intent: CopyPublicAddressIntent(address),
              size: actionSize(context),
              icon: Ico.copy,
            ),
          )
        else if (state.status == ShareStatus.connecting)
          SettingsKeyValueRow(
            'Public address',
            r.mode == ShareMode.quick
                ? 'Waiting for Cloudflare to assign an address.'
                : 'Waiting for the address to answer.',
            valueKey: const ValueKey('remote-address'),
            mono: false,
          )
        else
          SettingsKeyValueRow(
            'Public address',
            idleAddress,
            valueKey: const ValueKey('remote-address'),
            mono: false,
          ),
        if (!relay) ..._cloudflaredRows(r),
      ],
    );
  }

  List<Widget> _cloudflaredRows(RemoteController r) {
    final theme = context.bb;
    final info = r.cloudflared;
    final chosen = info?.chosen ?? false;
    if (info == null || !info.installed) {
      return [
        SettingsKeyValueRow(
          'cloudflared',
          r.installing
              ? 'Downloading…'
              : chosen
              ? 'The chosen file is missing: ${info?.path ?? ''}'
              : 'Not installed.',
          valueKey: const ValueKey('cloudflared-state'),
          mono: false,
        ),
        _cloudflaredNotes(
          r,
          chosen: chosen,
          intro: Text(
            "Download comes from Cloudflare's GitHub releases and is "
            'checked against its published checksum.',
            style: ts(
              theme.typeScale.uiSmall,
              theme.muted,
              weight: Weight.regular,
            ),
          ),
          download: PrimaryButton(
            key: const ValueKey('cloudflared-download'),
            label: 'Download cloudflared',
            intent: const InstallCloudflaredIntent(),
            size: actionSize(context),
            icon: Ico.download,
          ),
        ),
      ];
    }
    final version = info.version == null ? '' : ' ${info.version}';
    // A chosen file reads as chosen even when it is the managed copy's path.
    final managed = info.managed && !chosen;
    return [
      SettingsKeyValueRow(
        'cloudflared',
        chosen
            ? 'cloudflared$version, chosen file at ${info.path ?? ''}'
            : info.managed
            ? 'cloudflared$version, managed by BubblePaw'
            : 'cloudflared$version at ${info.path ?? ''}',
        valueKey: const ValueKey('cloudflared-state'),
        mono: false,
        trailing: managed
            ? SecondaryButton(
                key: const ValueKey('cloudflared-update'),
                label: r.updating
                    ? 'Updating…'
                    : info.updateAvailable
                    ? 'Update'
                    : 'Up to date',
                intent: const UpdateCloudflaredIntent(),
                size: actionSize(context),
              )
            : null,
      ),
      if (chosen ||
          r.cloudflaredError != null ||
          (r.restartForCloudflared && r.canChooseCloudflared))
        _cloudflaredNotes(r, chosen: chosen),
    ];
  }

  /// Under the cloudflared row: what to do about it ([intro] and [download]
  /// when it is missing), choosing a file or going back to the managed copy
  /// (this computer only), why Core refused a file, and that sharing must
  /// restart to run a new one.
  Widget _cloudflaredNotes(
    RemoteController r, {
    required bool chosen,
    Widget? intro,
    Widget? download,
  }) {
    final theme = context.bb;
    final canChoose = r.canChooseCloudflared;
    final error = r.cloudflaredError;
    final buttons = <Widget>[
      ?download,
      // Choosing is offered where there is no cloudflared yet, and to change
      // a choice already made.
      if (canChoose && (chosen || download != null))
        SecondaryButton(
          key: const ValueKey('cloudflared-choose'),
          label: chosen ? 'Choose another file…' : 'Choose file…',
          intent: const ChooseCloudflaredIntent(),
          size: actionSize(context),
          icon: Ico.folderOpen,
        ),
      if (canChoose && chosen)
        SecondaryButton(
          key: const ValueKey('cloudflared-use-managed'),
          label: 'Use managed copy',
          intent: const UseManagedCloudflaredIntent(),
          size: actionSize(context),
        ),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        SettingsSizes.factLabel + Space.md,
        0,
        Space.md,
        Space.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ?intro,
          if (error != null)
            Padding(
              padding: EdgeInsets.only(
                top: intro == null ? 0 : Space.xxs,
                bottom: buttons.isEmpty ? 0 : Space.sm,
              ),
              child: Text(
                error,
                key: const ValueKey('cloudflared-error'),
                style: ts(theme.typeScale.uiSmall, theme.dangerInk),
              ),
            ),
          if (r.restartForCloudflared && canChoose)
            Padding(
              padding: EdgeInsets.only(
                top: intro == null ? 0 : Space.xxs,
                bottom: buttons.isEmpty ? 0 : Space.sm,
              ),
              child: Text(
                'Restart sharing to run the new cloudflared.',
                key: const ValueKey('cloudflared-restart'),
                style: ts(
                  theme.typeScale.uiSmall,
                  theme.muted,
                  weight: Weight.regular,
                ),
              ),
            ),
          if (intro != null && buttons.isNotEmpty) const Gap(Space.sm),
          if (buttons.isNotEmpty)
            Wrap(spacing: Space.sm, runSpacing: Space.sm, children: buttons),
        ],
      ),
    );
  }

  Future<void> _choose(RemoteController r) async {
    final path = await widget.services.pickCloudflared();
    if (path == null) return;
    await r.chooseCloudflared(path);
  }

  // Paired devices.
  Widget _pairedSection(RemoteController r) {
    final theme = context.bb;
    final devices = r.devices;
    final now = r.now();
    return _Section(
      title: 'Paired devices',
      action: r.share.status == ShareStatus.online
          ? PrimaryButton(
              key: const ValueKey('remote-pair'),
              label: 'Pair a device',
              intent: const PairDeviceIntent(),
              size: actionSize(context),
              icon: Ico.plus,
            )
          : SecondaryButton(
              key: const ValueKey('remote-pair'),
              label: 'Pair a device',
              intent: const PairDeviceIntent(),
              size: actionSize(context),
              icon: Ico.plus,
            ),
      child: devices.isEmpty
          ? Text(
              'No paired devices. Pair a device to open this computer from a '
              'phone or laptop.',
              key: const ValueKey('remote-no-devices'),
              style: ts(
                theme.typeScale.ui,
                theme.muted,
                weight: Weight.regular,
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final d in devices)
                  Padding(
                    key: ValueKey('device-${d.id}'),
                    padding: const EdgeInsets.symmetric(vertical: Space.sm),
                    child: Row(
                      children: [
                        Icon20(
                          _kindGlyph(d.kind),
                          size: IconSize.md,
                          color: theme.muted,
                        ),
                        const Gap(Space.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                d.label,
                                style: ts(theme.typeScale.ui, theme.ink),
                              ),
                              Text(
                                lastSeenText(now, d.lastSeen),
                                style: ts(
                                  theme.typeScale.uiSmall,
                                  theme.muted,
                                  weight: Weight.regular,
                                ),
                              ),
                              if (d.egress)
                                Text(
                                  'Model traffic allowed',
                                  key: ValueKey('device-egress-${d.id}'),
                                  style: ts(
                                    theme.typeScale.uiSmall,
                                    theme.muted,
                                    weight: Weight.regular,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const Gap(Space.sm),
                        _Tag(profileName(d.profile)),
                        const Gap(Space.xxs),
                        TextBtn(
                          'Revoke',
                          key: ValueKey('revoke-${d.id}'),
                          intent: RevokeDeviceIntent(d.id),
                          size: actionSize(context),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }

  Future<void> _saveToken(RemoteController r) async {
    await r.saveToken(_token.text);
    if (!r.tokenOpen) _token.clear();
  }

  Future<void> _revoke(
    RemoteController r,
    String id,
    BuildContext context,
  ) async {
    final device = r.devices.where((d) => d.id == id).firstOrNull;
    if (device == null) return;
    final sure = await confirmRevoke(context, device);
    if (sure) await r.revoke(device.id);
  }
}

Ico _kindGlyph(String kind) {
  final k = kind.toLowerCase();
  if (k.contains('phone')) return Ico.smartphone;
  if (k.contains('tablet')) return Ico.tablet;
  if (k.contains('laptop')) return Ico.laptop;
  return Ico.monitor;
}

/// A heading with an optional action at its end, over [child].
/// The first and last characters of a fingerprint, `ef013d2a…b37053a1`.
String shortFingerprint(String fingerprint) => fingerprint.length <= 20
    ? fingerprint
    : '${fingerprint.substring(0, 8)}…'
          '${fingerprint.substring(fingerprint.length - 8)}';

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child, this.action});

  final String title;
  final Widget child;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = context.bb;
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: ts(
                      theme.typeScale.h2,
                      theme.ink,
                      weight: Weight.strong,
                    ),
                  ),
                ),
              ),
              ?action,
            ],
          ),
          const Gap(Space.md),
          child,
        ],
      ),
    );
  }
}

class _SubPanel extends StatelessWidget {
  const _SubPanel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = context.bb;
    return Padding(
      padding: const EdgeInsets.only(left: Space.md, bottom: Space.sm),
      child: DecoratedBox(
        decoration: BlockDecoration(
          color: theme.surface2,
          borderRadius: BorderRadius.circular(Radii.lg),
        ),
        child: Padding(padding: const EdgeInsets.all(Space.md), child: child),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = context.bb;
    return DecoratedBox(
      decoration: BlockDecoration(
        color: theme.surface2,
        borderRadius: BorderRadius.circular(Radii.sm),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.xs,
          vertical: Space.hair,
        ),
        child: Text(
          text,
          style: ts(
            theme.typeScale.uiSmall,
            theme.muted,
            weight: Weight.regular,
          ),
        ),
      ),
    );
  }
}

class _NoHost extends StatelessWidget {
  const _NoHost();

  @override
  Widget build(BuildContext context) => const NoticeBox(
    key: ValueKey('remote-no-host'),
    tone: NoticeTone.info,
    child: Text(
      'This computer has no host to share. Start the host in BubblePaw first.',
    ),
  );
}
