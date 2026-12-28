// Remote access > Device key: this device's identity, the key file to export
// or import, and regenerating it. The dialogs here ask for the passphrase and
// say what the change breaks before it happens.

import 'dart:async';

import 'package:bb_files/bb_files.dart';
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
import 'settings_intents.dart';
import 'settings_widgets.dart';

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
                child: Button.quiet(
                  label: 'Remote access',
                  key: const ValueKey('key-back'),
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
                trailing: Button.quiet(
                  label: 'Copy',
                  key: const ValueKey('key-copy'),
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
            label: 'File locked with a passphrase',
            description: 'The same key works in other BubbleBuffer apps.',
            trailing: Button.secondary(
              key: const ValueKey('key-export'),
              label: 'Export',
              semanticLabel: 'Export key file',
              icon: Ico.download,
              intent: const OpenKeyExportIntent(),
            ),
          ),
          SettingsRow(
            label: 'Key from another device',
            description:
                "Replaces this device's key. Existing pairings stop working.",
            trailing: Button.secondary(
              key: const ValueKey('key-import'),
              label: 'Import',
              semanticLabel: 'Import key file',
              icon: Ico.folderOpen,
              intent: const OpenKeyImportIntent(),
            ),
          ),
          const SettingsHeading('New key', top: Space.md),
          NoticeBox(
            key: const ValueKey('key-regen-warning'),
            tone: NoticeTone.danger,
            child: Text(_consequence(remote.devices.length, hostCount)),
          ),
          const Gap(Space.md),
          Align(
            alignment: Alignment.centerLeft,
            child: Button.danger(
              key: const ValueKey('key-regenerate'),
              label: 'Regenerate',
              semanticLabel: 'Regenerate device key',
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
          // A phone's save dialog lets the person rename the file and does not
          // say what it became.
          if (widget.services.keyFileInDownloads) ...[
            NoticeBox(
              key: const ValueKey('export-saved'),
              tone: NoticeTone.good,
              child: Text(
                'Saved ${saved.split(RegExp(r'[\\/]')).last} to Downloads.',
              ),
            ),
            const Gap(Space.md),
          ],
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
        footer: DialogButtons(
          children: [
            Button.primary(
              key: const ValueKey('export-done'),
              label: 'Done',
              intent: const DismissIntent(),
            ),
          ],
        ),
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
        title: 'Export device key',
        body: [
          Text(
            "The file holds this device's key. Anyone with the file and "
            'passphrase can act as this device.',
            style: ts(theme.typeScale.ui, theme.ink),
          ),
          const Gap(Space.md),
          Field(
            label: 'Passphrase',
            hint: 'At least 8 characters.',
            error: _short ? 'Use at least 8 characters.' : null,
            controller: _first,
            fieldKey: const ValueKey('export-pass1'),
            obscured: true,
          ),
          const Gap(Space.lg),
          Field(
            label: 'Repeat the passphrase',
            error: _differs ? 'The passphrases differ.' : null,
            controller: _second,
            fieldKey: const ValueKey('export-pass2'),
            obscured: true,
          ),
          const Gap(Space.lg),
          if (_error != null)
            Text(
              _error!,
              key: const ValueKey('export-error'),
              style: ts(theme.typeScale.ui, theme.dangerInk),
            ),
        ],
        footer: DialogButtons(
          children: [
            Button.secondary(label: 'Cancel', intent: const DismissIntent()),
            Button.primary(
              key: const ValueKey('export-save'),
              label: 'Export',
              icon: Ico.download,
              intent: const SaveKeyFileIntent(),
            ),
          ],
        ),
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
  PickedFile? _file;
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
    final picked = await widget.services.files?.pick(
      kinds: const [
        FileKind('BubblePaw device key', ['bpkey']),
      ],
      confirm: 'Import',
    );
    if (picked != null && mounted) setState(() => _file = picked);
  }

  Future<void> _import() async {
    final file = _file?.path;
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
        footer: DialogButtons(
          children: [
            Button.primary(
              key: const ValueKey('import-close'),
              label: 'Done',
              intent: const DismissIntent(),
            ),
          ],
        ),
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
        title: 'Import device key',
        body: [
          NoticeBox(
            tone: NoticeTone.danger,
            child: Text(
              'This device\'s key is replaced. All '
              '${_counted(count, 'paired device', 'paired devices')} and '
              '${_counted(widget.hostCount, 'host', 'hosts')} stop '
              'recognising it and are cleared.',
            ),
          ),
          const Gap(Space.lg),
          Labelled(
            label: 'Key file',
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    // The name only: a phone keeps the picked file in a folder
                    // of the app's own.
                    _file?.name ?? 'No file chosen',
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
                Button.secondary(
                  key: const ValueKey('import-choose'),
                  label: 'Choose',
                  semanticLabel: 'Choose key file',
                  icon: Ico.folderOpen,
                  intent: const ChooseKeyFileIntent(),
                ),
              ],
            ),
          ),
          const Gap(Space.lg),
          Field(
            label: 'Passphrase',
            error: _error,
            controller: _pass,
            fieldKey: const ValueKey('import-pass'),
            obscured: true,
          ),
          const Gap(Space.lg),
        ],
        footer: DialogButtons(
          children: [
            Button.secondary(label: 'Cancel', intent: const DismissIntent()),
            Opacity(
              opacity: ready ? 1 : Alpha.muted,
              child: const Button.danger(
                key: ValueKey('import-key'),
                label: 'Import',
                intent: ImportKeyIntent(),
              ),
            ),
          ],
        ),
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
        footer: DialogButtons(
          children: [
            Button.primary(
              key: const ValueKey('regen-close'),
              label: 'Done',
              intent: const DismissIntent(),
            ),
          ],
        ),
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
        footer: DialogButtons(
          children: [
            Button.secondary(label: 'Cancel', intent: const DismissIntent()),
            Button.danger(
              key: const ValueKey('regen-confirm'),
              label: 'Regenerate',
              icon: Ico.trash,
              intent: const RegenerateKeyIntent(),
            ),
          ],
        ),
      ),
    );
  }
}
