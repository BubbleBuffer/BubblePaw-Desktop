// Remote access > Device key: this device's identity, the key file to export
// or import, and regenerating it. The dialogs here ask for the passphrase and
// say what the change breaks before it happens.

import 'dart:async';

import 'package:bb_ui/chat.dart' hide NoticeTone;
import 'package:bb_ui/bb_ui.dart';
import 'package:flutter/widgets.dart';

import '../app_tokens.dart';
import '../platform/key_files.dart' show KeyFileException;
import '../platform/releases.dart';
import '../remote/remote_access.dart';
import '../remote/remote_controller.dart';
import 'action_widgets.dart';
import 'remote_dialog_intents.dart';
import 'remote_dialogs.dart';
import 'settings_intents.dart';
import 'settings_widgets.dart';
import 'text_box.dart';

class DeviceKeyPage extends StatelessWidget {
  const DeviceKeyPage({
    super.key,
    required this.remote,
    required this.services,
    required this.onBack,
    this.hostCount = 0,
  });

  final RemoteController remote;
  final PlatformServices services;

  /// How many hosts this device can open; they stop recognising it when the
  /// key changes.
  final int hostCount;

  /// Back to Remote access.
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final key = remote.key;
    final compact = sizeClassOf(context).isCompact;
    return Actions(
      actions: {
        DeviceKeyBackIntent: IntentAction<DeviceKeyBackIntent>(
          (_, _) => onBack(),
        ),
        CopyDeviceIdIntent: IntentAction<CopyDeviceIdIntent>(
          (_, _) => unawaited(services.copy(key?.id ?? '')),
        ),
        OpenKeyExportIntent: IntentAction<OpenKeyExportIntent>(
          (_, _) => unawaited(
            showModalPanel<void>(
              context,
              (_) => AdaptiveLayout(
                builder: (_, _) =>
                    _ExportDialog(remote: remote, services: services),
              ),
              width: Panels.keyExport.width,
              height: Panels.keyExport.height,
              shrink: true,
            ),
          ),
        ),
        OpenKeyImportIntent: IntentAction<OpenKeyImportIntent>(
          (_, _) => unawaited(
            showModalPanel<void>(
              context,
              (_) => AdaptiveLayout(
                builder: (_, _) => _ImportDialog(
                  remote: remote,
                  services: services,
                  hostCount: hostCount,
                ),
              ),
              width: Panels.keyImport.width,
              height: Panels.keyImport.height,
              shrink: true,
            ),
          ),
        ),
        AskRegenerateKeyIntent: IntentAction<AskRegenerateKeyIntent>(
          (_, _) => unawaited(
            showModalPanel<void>(
              context,
              (_) => AdaptiveLayout(
                builder: (_, _) =>
                    _RegenerateDialog(remote: remote, hostCount: hostCount),
              ),
              width: Panels.keyRegenerate.width,
              height: Panels.keyRegenerate.height,
              shrink: true,
            ),
          ),
        ),
      },
      child: SettingsPage(
        title: 'Device key',
        onBack: onBack,
        backKey: const ValueKey('settings-page-back'),
        children: [
          if (!compact)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.lg),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextBtn(
                  'Remote access',
                  key: const ValueKey('key-back'),
                  size: actionSize(context),
                  icon: Ico.chevronLeft,
                  intent: const DeviceKeyBackIntent(),
                ),
              ),
            ),
          const SettingsHeading('Current key'),
          GroupCard(
            children: [
              SettingsKeyValueRow(
                'Device ID',
                key?.id ?? '',
                valueKey: const ValueKey('key-id'),
                trailing: TextBtn(
                  'Copy',
                  key: const ValueKey('key-copy'),
                  size: actionSize(context),
                  icon: Ico.copy,
                  intent: const CopyDeviceIdIntent(),
                ),
              ),
              SettingsKeyValueRow(
                'Fingerprint',
                _spaced(key?.fingerprint ?? ''),
                valueKey: const ValueKey('key-fingerprint'),
              ),
            ],
          ),
          const Gap(Space.md),
          const SettingsHeading('Key file', top: Space.md),
          SettingsRow(
            label: 'Export key file',
            description:
                'Saves a .bpkey file locked with a passphrase you choose. The '
                'same key works in other BubbleBuffer apps.',
            trailing: SecondaryButton(
              key: const ValueKey('key-export'),
              label: 'Export…',
              size: actionSize(context),
              icon: Ico.download,
              intent: const OpenKeyExportIntent(),
            ),
          ),
          SettingsRow(
            label: 'Import key file',
            description:
                "Replaces this device's key. Existing pairings stop working.",
            trailing: SecondaryButton(
              key: const ValueKey('key-import'),
              label: 'Import…',
              size: actionSize(context),
              icon: Ico.folderOpen,
              intent: const OpenKeyImportIntent(),
            ),
          ),
          const SettingsHeading('Regenerate', top: Space.md),
          NoticeBox(
            key: const ValueKey('key-regen-warning'),
            tone: NoticeTone.danger,
            child: Text(_consequence(remote.devices.length, hostCount)),
          ),
          const Gap(Space.md),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlineButton(
              key: const ValueKey('key-regenerate'),
              label: 'Regenerate device key…',
              danger: true,
              icon: Ico.trash,
              intent: const AskRegenerateKeyIntent(),
            ),
          ),
        ],
      ),
    );
  }
}

/// Groups of four, as the fingerprint is easier to compare.
String _spaced(String hex) => [
  for (var i = 0; i < hex.length; i += 4)
    hex.substring(i, i + 4 > hex.length ? hex.length : i + 4),
].join(' ');

String _consequence(int devices, int hosts) {
  if (devices + hosts == 0) {
    return 'Regenerating creates a new device ID. This device has no '
        'pairings yet, so nothing else breaks.';
  }
  return 'Regenerating creates a new device ID. All '
      '${_counted(devices, 'paired device', 'paired devices')} and '
      '${_counted(hosts, 'host you can open', 'hosts you can open')} stop '
      'recognising this device, and each pairing has to be done again.';
}

String _counted(int n, String one, String many) => '$n ${n == 1 ? one : many}';

class _ExportDialog extends StatefulWidget {
  const _ExportDialog({required this.remote, required this.services});

  final RemoteController remote;
  final PlatformServices services;

  @override
  State<_ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends State<_ExportDialog> {
  final _first = TextEditingController();
  final _second = TextEditingController();
  bool _busy = false;
  String? _savedAs;
  String? _error;

  @override
  void initState() {
    super.initState();
    _first.addListener(_changed);
    _second.addListener(_changed);
  }

  void _changed() => setState(() => _error = null);

  @override
  void dispose() {
    _first.dispose();
    _second.dispose();
    super.dispose();
  }

  bool get _short => _first.text.isNotEmpty && _first.text.length < 8;
  bool get _differs => _second.text.isNotEmpty && _first.text != _second.text;
  bool get _ready => _first.text.length >= 8 && _first.text == _second.text;

  Future<void> _save() async {
    final id = widget.remote.key?.id ?? 'key';
    final name = 'bubblepaw-${id.length >= 9 ? id.substring(0, 9) : id}.bpkey';
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final contents = await widget.remote.exportKey(_first.text);
      // The dialog was closed meanwhile: nothing is saved.
      if (!mounted) return;
      final path = await widget.services.saveKeyFile(name, contents);
      if (path == null || !mounted) {
        if (mounted) setState(() => _busy = false);
        return;
      }
      setState(() => _savedAs = path);
    } on KeyFileException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on Object {
      if (mounted) {
        setState(
          () => _error = widget.services.keyFileInDownloads
              ? 'Could not save the key file to Downloads. Check that the '
                    'folder can be written to.'
              : 'Could not save the key file. Choose a file name that does '
                    'not exist yet.',
        );
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.bb;
    final saved = _savedAs;
    if (saved != null) {
      return DialogFrame(
        title: 'Key file saved',
        body: [
          NoticeBox(
            key: const ValueKey('export-saved'),
            tone: NoticeTone.good,
            child: Text(
              // A phone's save dialog lets the person rename the file and
              // does not say what it became.
              widget.services.keyFileInDownloads
                  ? 'Saved ${saved.split(RegExp(r'[\\/]')).last} to Downloads.'
                  : 'Saved the key file.',
            ),
          ),
          const Gap(Space.md),
          Text(
            'The file cannot be opened without its passphrase, and the '
            'passphrase cannot be recovered.',
            style: ts(
              theme.typeScale.uiSmall,
              theme.muted,
              weight: Weight.regular,
            ),
          ),
        ],
        footer: dialogFooter([
          PrimaryButton(
            key: const ValueKey('export-done'),
            label: 'Done',
            size: actionSize(context),
            intent: const DismissIntent(),
          ),
        ]),
      );
    }
    return Actions(
      actions: {
        SaveKeyFileIntent: IntentAction<SaveKeyFileIntent>(
          (_, _) => unawaited(_save()),
          enabled: (_) => _ready && !_busy,
        ),
      },
      child: DialogFrame(
        title: 'Export key file',
        body: [
          Text(
            "The file holds this device's key. Anyone with the file and "
            'passphrase can act as this device.',
            style: ts(theme.typeScale.ui, theme.ink),
          ),
          const Gap(Space.md),
          LabeledField(
            label: 'Passphrase',
            hint: 'At least 8 characters.',
            error: _short ? 'Use at least 8 characters.' : '',
            child: TextBox(
              controller: _first,
              fieldKey: const ValueKey('export-pass1'),
              label: 'Passphrase',
              obscure: true,
              invalid: _short,
            ),
          ),
          LabeledField(
            label: 'Repeat the passphrase',
            error: _differs ? 'The passphrases differ.' : '',
            child: TextBox(
              controller: _second,
              fieldKey: const ValueKey('export-pass2'),
              label: 'Repeat the passphrase',
              obscure: true,
              invalid: _differs,
            ),
          ),
          if (_error != null)
            Text(
              _error!,
              key: const ValueKey('export-error'),
              style: ts(theme.typeScale.ui, theme.dangerInk),
            ),
        ],
        footer: dialogFooter([
          SecondaryButton(
            label: 'Cancel',
            size: actionSize(context),
            intent: const DismissIntent(),
          ),
          PrimaryButton(
            key: const ValueKey('export-save'),
            label: 'Save key file',
            size: actionSize(context),
            icon: Ico.download,
            intent: const SaveKeyFileIntent(),
          ),
        ]),
      ),
    );
  }
}

class _ImportDialog extends StatefulWidget {
  const _ImportDialog({
    required this.remote,
    required this.services,
    required this.hostCount,
  });

  final RemoteController remote;
  final int hostCount;
  final PlatformServices services;

  @override
  State<_ImportDialog> createState() => _ImportDialogState();
}

class _ImportDialogState extends State<_ImportDialog> {
  final _pass = TextEditingController();
  String? _file;
  bool _busy = false;
  KeyChange? _done;
  String? _error;

  @override
  void initState() {
    super.initState();
    _pass.addListener(() => setState(() => _error = null));
  }

  @override
  void dispose() {
    _pass.dispose();
    super.dispose();
  }

  Future<void> _choose() async {
    final path = await widget.services.pickKeyFile();
    if (path != null && mounted) setState(() => _file = path);
  }

  Future<void> _import() async {
    final file = _file;
    if (file == null || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final change = await widget.remote.importKey(file, _pass.text);
      if (mounted) setState(() => _done = change);
    } on Object {
      if (mounted) {
        setState(
          () => _error =
              'The key was not imported. Check the passphrase and the '
              'file. Nothing changed.',
        );
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.bb;
    final done = _done;
    if (done != null) {
      return DialogFrame(
        title: 'Key imported',
        body: [
          NoticeBox(
            key: const ValueKey('import-done'),
            tone: NoticeTone.good,
            child: Text(
              done.clearedDevices + done.clearedHosts == 0 &&
                      done.oldId == done.id
                  ? 'This device already had this key. Nothing changed.'
                  : 'This device is now ${done.id}. All pairings were cleared.',
            ),
          ),
        ],
        footer: dialogFooter([
          PrimaryButton(
            key: const ValueKey('import-close'),
            label: 'Done',
            size: actionSize(context),
            intent: const DismissIntent(),
          ),
        ]),
      );
    }
    final count = widget.remote.devices.length;
    final ready = _file != null && _pass.text.isNotEmpty;
    return Actions(
      actions: {
        ChooseKeyFileIntent: IntentAction<ChooseKeyFileIntent>(
          (_, _) => unawaited(_choose()),
        ),
        ImportKeyIntent: IntentAction<ImportKeyIntent>(
          (_, _) => unawaited(_import()),
          enabled: (_) => ready && !_busy,
        ),
      },
      child: DialogFrame(
        title: 'Import key file',
        body: [
          NoticeBox(
            tone: NoticeTone.danger,
            child: Text(
              'Importing replaces this device\'s key. All '
              '${_counted(count, 'paired device', 'paired devices')} and '
              '${_counted(widget.hostCount, 'host', 'hosts')} stop '
              'recognising it and are cleared.',
            ),
          ),
          const Gap(Space.lg),
          LabeledField(
            label: 'Key file',
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    // The name only: a phone keeps the picked file in a folder
                    // of the app's own.
                    _file?.split(RegExp(r'[\\/]')).last ?? 'No file chosen',
                    key: const ValueKey('import-file'),
                    overflow: TextOverflow.ellipsis,
                    style: ts(
                      theme.typeScale.uiSmall,
                      theme.ink,
                      mono: true,
                      weight: Weight.regular,
                    ),
                  ),
                ),
                const Gap(Space.sm),
                SecondaryButton(
                  key: const ValueKey('import-choose'),
                  label: 'Choose file…',
                  size: actionSize(context),
                  icon: Ico.folderOpen,
                  intent: const ChooseKeyFileIntent(),
                ),
              ],
            ),
          ),
          LabeledField(
            label: 'Passphrase',
            error: _error ?? '',
            child: TextBox(
              controller: _pass,
              fieldKey: const ValueKey('import-pass'),
              label: 'Passphrase',
              obscure: true,
              invalid: _error != null,
            ),
          ),
        ],
        footer: dialogFooter([
          SecondaryButton(
            label: 'Cancel',
            size: actionSize(context),
            intent: const DismissIntent(),
          ),
          Opacity(
            opacity: ready ? 1 : Alpha.muted,
            child: const OutlineButton(
              key: ValueKey('import-key'),
              label: 'Import key',
              danger: true,
              intent: ImportKeyIntent(),
            ),
          ),
        ]),
      ),
    );
  }
}

class _RegenerateDialog extends StatefulWidget {
  const _RegenerateDialog({required this.remote, required this.hostCount});

  final RemoteController remote;
  final int hostCount;

  @override
  State<_RegenerateDialog> createState() => _RegenerateDialogState();
}

class _RegenerateDialogState extends State<_RegenerateDialog> {
  bool _busy = false;
  KeyChange? _done;
  String? _error;

  Future<void> _regenerate() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final change = await widget.remote.regenerateKey();
      if (mounted) setState(() => _done = change);
    } on Object {
      if (mounted) {
        setState(() => _error = 'The key was not changed. Try again.');
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.bb;
    final done = _done;
    if (done != null) {
      return DialogFrame(
        title: 'Key regenerated',
        body: [
          NoticeBox(
            key: const ValueKey('regen-done'),
            tone: NoticeTone.good,
            child: Text(
              'This device is now ${done.id}. All pairings were cleared.',
            ),
          ),
        ],
        footer: dialogFooter([
          PrimaryButton(
            key: const ValueKey('regen-close'),
            label: 'Done',
            size: actionSize(context),
            intent: const DismissIntent(),
          ),
        ]),
      );
    }
    return Actions(
      actions: {
        RegenerateKeyIntent: IntentAction<RegenerateKeyIntent>(
          (_, _) => unawaited(_regenerate()),
          enabled: (_) => !_busy,
        ),
      },
      child: DialogFrame(
        title: 'Regenerate device key?',
        body: [
          NoticeBox(
            tone: NoticeTone.danger,
            child: Text(
              _consequence(widget.remote.devices.length, widget.hostCount),
            ),
          ),
          const Gap(Space.md),
          Text(
            'This cannot be undone. Export the current key file first if you '
            'may want it back.',
            style: ts(theme.typeScale.ui, theme.ink),
          ),
          if (_error != null) ...[
            const Gap(Space.sm),
            Text(
              _error!,
              key: const ValueKey('regen-error'),
              style: ts(theme.typeScale.ui, theme.dangerInk),
            ),
          ],
        ],
        footer: dialogFooter([
          SecondaryButton(
            label: 'Cancel',
            size: actionSize(context),
            intent: const DismissIntent(),
          ),
          OutlineButton(
            key: const ValueKey('regen-confirm'),
            label: 'Regenerate and clear pairings',
            danger: true,
            icon: Ico.trash,
            intent: const RegenerateKeyIntent(),
          ),
        ]),
      ),
    );
  }
}
