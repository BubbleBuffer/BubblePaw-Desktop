// The dialogs of Remote access: Pair a device (code, number to compare and
// device name, done) and Revoke. Each is a modal panel over Settings.

import 'dart:async';

import 'package:bb_ui/chat.dart' hide NoticeTone;
import 'package:bb_ui/bb_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:qr/qr.dart';

import '../app_tokens.dart';
import '../remote/pairing_flow.dart';
import '../remote/remote_access.dart';
import '../remote/remote_controller.dart';
import 'action_widgets.dart';
import 'remote_dialog_intents.dart';
import 'settings_widgets.dart';

/// "Pair a device". Resolves when the dialog closes.
Future<void> showPairDialog(
  BuildContext context, {
  required RemoteController remote,
  required String reachLabel,
  Future<void> Function(String text)? onCopy,
}) async {
  final flow = PairingFlow(access: remote.access, onAdded: remote.deviceAdded);
  unawaited(flow.createCode());
  try {
    await showModalPanel<void>(
      context,
      (_) => AdaptiveLayout(
        builder: (_, _) =>
            PairDialog(flow: flow, reachLabel: reachLabel, onCopy: onCopy),
      ),
      width: Panels.pairDevice.width,
      height: Panels.pairDevice.height,
      shrink: true,
    );
  } finally {
    await flow.cancel();
    flow.dispose();
  }
}

String profileName(String profile) => switch (profile) {
  'read' => 'Read',
  'edit' => 'Edit',
  'full' => 'Full',
  final other => other,
};

class PairDialog extends StatelessWidget {
  const PairDialog({
    super.key,
    required this.flow,
    required this.reachLabel,
    this.onCopy,
  });

  /// Copies text to the clipboard; null hides "Copy pairing link".
  final Future<void> Function(String text)? onCopy;

  final PairingFlow flow;

  /// "Relay" or "Cloudflare Tunnel", for the last step.
  final String reachLabel;

  Future<void> _decline(BuildContext context) async {
    final navigator = Navigator.of(context);
    await flow.decline();
    await navigator.maybePop();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: flow,
    builder: (context, _) => Actions(
      actions: {
        MakePairingCodeIntent: IntentAction<MakePairingCodeIntent>(
          (_, _) => unawaited(flow.createCode()),
          enabled: (_) => !flow.busy,
        ),
        CopyPairingLinkIntent: IntentAction<CopyPairingLinkIntent>(
          (_, _) => unawaited(onCopy!(flow.offer!.qrPayload)),
          enabled: (_) => onCopy != null && flow.offer != null,
        ),
        NewPairingCodeIntent: IntentAction<NewPairingCodeIntent>(
          (_, _) => unawaited(flow.newCode()),
        ),
        PairingMismatchIntent: IntentAction<PairingMismatchIntent>(
          (_, context) => unawaited(_decline(context)),
        ),
        PairingMatchIntent: IntentAction<PairingMatchIntent>(
          (_, _) => unawaited(flow.approve()),
          enabled: (_) => !flow.busy && flow.canApprove,
        ),
      },
      child: switch (flow.step) {
        PairingStep.code => _codeStep(context),
        PairingStep.compare => _compareStep(context),
        PairingStep.added => _addedStep(context),
      },
    ),
  );

  Widget _openingStep(BuildContext context) {
    final theme = context.bb;
    final error = flow.error;
    return DialogFrame(
      title: 'Pair a device',
      step: 'Step 1 of 2',
      body: [
        if (error != null)
          Text(
            error,
            key: const ValueKey('pair-error'),
            style: ts(theme.typeScale.ui, theme.dangerInk),
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.xl),
            child: Center(
              child: Semantics(
                label: 'Making a pairing code',
                child: const Spinner(key: ValueKey('pair-loading')),
              ),
            ),
          ),
      ],
      footer: DialogButtons(
        children: [
          Button.secondary(
            key: const ValueKey('pair-cancel'),
            label: 'Cancel',
            intent: const DismissIntent(),
          ),
          if (error != null)
            Button.primary(
              key: const ValueKey('pair-retry'),
              label: 'Retry',
              icon: Ico.refresh,
              intent: const MakePairingCodeIntent(),
            ),
        ],
      ),
    );
  }

  Widget _codeStep(BuildContext context) {
    final offer = flow.offer;
    if (offer == null) return _openingStep(context);
    final theme = context.bb;
    final compact = sizeClassOf(context).isCompact;
    final code = offer.code.length == 10
        ? '${offer.code.substring(0, 5)}-${offer.code.substring(5)}'
        : offer.code;
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Code',
          style: ts(
            theme.typeScale.uiSmall,
            theme.muted,
            weight: Weight.regular,
          ),
        ),
        const Gap(Space.xxs),
        Text(
          code,
          key: const ValueKey('pair-code'),
          style: ts(
            theme.typeScale.h2,
            theme.ink,
            weight: Weight.strong,
            mono: true,
          ),
        ),
        const Gap(Space.sm),
        Row(
          children: [
            Icon20(Ico.clock, size: IconSize.sm, color: theme.muted),
            const Gap(Space.xs),
            Text(
              flow.expired
                  ? 'Code expired'
                  : 'Expires in ${countdownText(flow.secondsLeft)}',
              key: const ValueKey('pair-countdown'),
              style: ts(
                theme.typeScale.ui,
                theme.muted,
                weight: Weight.regular,
              ),
            ),
          ],
        ),
        const Gap(Space.md),
        Text(
          'Address in the QR code and the code',
          style: ts(
            theme.typeScale.uiSmall,
            theme.muted,
            weight: Weight.regular,
          ),
        ),
        Text(
          offer.address,
          key: const ValueKey('pair-address'),
          style: ts(
            theme.typeScale.uiSmall,
            theme.ink,
            mono: true,
            weight: Weight.regular,
          ),
        ),
      ],
    );
    final qr = QrView(
      data: offer.qrPayload,
      size: compact ? SettingsSizes.qrCompact : SettingsSizes.qr,
    );
    return DialogFrame(
      title: 'Pair a device',
      step: 'Step 1 of 2',
      body: [
        if (compact)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [qr, const Gap(Space.lg), details],
          )
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              qr,
              const Gap(Space.xl),
              Expanded(child: details),
            ],
          ),
        const Gap(Space.lg),
        Text(
          'On the new device, choose Add a host, then scan the QR code or '
          'paste the pairing link. The code works once.',
          style: ts(
            theme.typeScale.uiSmall,
            theme.muted,
            weight: Weight.regular,
          ),
        ),
        if (onCopy != null) ...[
          const Gap(Space.md),
          Align(
            alignment: Alignment.centerLeft,
            child: Button.secondary(
              key: const ValueKey('pair-copy-link'),
              label: 'Copy link',
              semanticLabel: 'Copy link for pairing',
              icon: Ico.copy,
              intent: const CopyPairingLinkIntent(),
            ),
          ),
        ],
      ],
      footer: DialogButtons(
        leading: flow.expired
            ? null
            : Row(
                children: [
                  Icon20(Ico.loader, size: IconSize.sm, color: theme.muted),
                  const Gap(Space.xs),
                  Flexible(
                    child: Text(
                      'Waiting for the new device',
                      style: ts(
                        theme.typeScale.uiSmall,
                        theme.muted,
                        weight: Weight.regular,
                      ),
                    ),
                  ),
                ],
              ),
        children: [
          Button.secondary(
            key: const ValueKey('pair-new-code'),
            label: 'New code',
            icon: Ico.refresh,
            intent: const NewPairingCodeIntent(),
          ),
          Button.secondary(
            key: const ValueKey('pair-cancel'),
            label: 'Cancel',
            intent: const DismissIntent(),
          ),
        ],
      ),
    );
  }

  Widget _compareStep(BuildContext context) {
    final theme = context.bb;
    final request = flow.request!;
    final digits = request.comparison;
    final shown = digits.length == 6
        ? '${digits.substring(0, 3)} ${digits.substring(3)}'
        : digits;
    return DialogFrame(
      title: 'Confirm the number',
      step: 'Step 2 of 2',
      body: [
        Text(
          '${request.deviceName} wants to pair. Check that this number is '
          'the same on that device.',
          style: ts(theme.typeScale.ui, theme.ink),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.xl),
          child: Center(
            child: Semantics(
              label: 'Number to compare',
              child: Text(
                shown,
                key: const ValueKey('pair-number'),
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
        Text(
          'If the numbers differ, someone else may be using the code. Choose '
          'No match; the code is cancelled.',
          style: ts(
            theme.typeScale.uiSmall,
            theme.muted,
            weight: Weight.regular,
          ),
        ),
        const Gap(Space.lg),
        Field(
          label: 'Device name',
          initialValue: flow.deviceName,
          fieldKey: const ValueKey('pair-name'),
          onChanged: flow.setDeviceName,
        ),
        if (flow.error != null) ...[
          const Gap(Space.sm),
          Text(
            flow.error!,
            key: const ValueKey('pair-error'),
            style: ts(theme.typeScale.ui, theme.dangerInk),
          ),
        ],
      ],
      footer: DialogButtons(
        children: [
          Button.secondary(
            key: const ValueKey('pair-mismatch'),
            label: 'No match',
            intent: const PairingMismatchIntent(),
          ),
          Button.primary(
            key: const ValueKey('pair-match'),
            label: 'Match',
            intent: const PairingMatchIntent(),
          ),
        ],
      ),
    );
  }

  Widget _addedStep(BuildContext context) {
    final device = flow.added!;
    final name = device.label.isEmpty ? 'The device' : device.label;
    return DialogFrame(
      title: 'Device added',
      body: [
        NoticeBox(
          key: const ValueKey('pair-added'),
          tone: NoticeTone.good,
          child: Text('$name can now open this computer.'),
        ),
        const Gap(Space.md),
        GroupCard(
          children: [
            SettingsKeyValueRow(
              'Reaches this host by',
              reachLabel,
              mono: false,
            ),
          ],
        ),
      ],
      footer: DialogButtons(
        children: [
          Button.primary(
            key: const ValueKey('pair-done'),
            label: 'Done',
            intent: const DismissIntent(),
          ),
        ],
      ),
    );
  }
}

/// A QR code for [data]: dark modules on a light plate, whatever the theme,
/// so a camera reads it.
class QrView extends StatelessWidget {
  const QrView({super.key, required this.data, this.size = SettingsSizes.qr});

  final String data;
  final double size;

  @override
  Widget build(BuildContext context) {
    final code = QrCode.fromData(
      data: data,
      errorCorrectLevel: QrErrorCorrectLevel.M,
    );
    return Semantics(
      label: 'QR code with the pairing details',
      image: true,
      excludeSemantics: true,
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          key: const ValueKey('pair-qr'),
          painter: _QrPainter(QrImage(code)),
        ),
      ),
    );
  }
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.image);

  final QrImage image;

  @override
  void paint(Canvas canvas, Size size) {
    const quiet = 2;
    final count = image.moduleCount + quiet * 2;
    final cell = size.width / count;
    canvas.drawRect(Offset.zero & size, Paint()..color = QrColors.plate);
    final dark = Paint()..color = QrColors.module;
    for (var y = 0; y < image.moduleCount; y++) {
      for (var x = 0; x < image.moduleCount; x++) {
        if (image.isDark(y, x)) {
          canvas.drawRect(
            Rect.fromLTWH(
              (x + quiet) * cell,
              (y + quiet) * cell,
              cell + 0.5,
              cell + 0.5,
            ),
            dark,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.image != image;
}

/// Asks to revoke [device]. True when confirmed.
Future<bool> confirmRevoke(BuildContext context, DeviceEntry device) =>
    showConfirm(
      context,
      title: 'Revoke ${device.label}?',
      message:
          'It can no longer open this computer until it is paired again. Its '
          'chats on this computer stay.',
      confirmLabel: 'Revoke',
      danger: true,
    );
