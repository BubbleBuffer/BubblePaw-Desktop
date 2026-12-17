// General: theme, how finished turns are shown, and what happens at login and
// when the window closes.

import 'package:agent_kit/agent_kit.dart';
import 'package:bb_ui/bb_ui.dart';

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../host_controller.dart';
import '../preferences.dart';
import 'settings_intents.dart';
import 'settings_widgets.dart';

/// The line the section list shows under "General".
String themeSummary(ThemeSetting theme) => switch (theme) {
  ThemeSetting.system => 'System theme',
  ThemeSetting.light => 'Light theme',
  ThemeSetting.dark => 'Dark theme',
};

class GeneralPage extends StatelessWidget {
  const GeneralPage({
    super.key,
    required this.controller,
    this.onBack,
    this.phone = false,
  });

  final HostController controller;
  final VoidCallback? onBack;

  /// The phone has no startup, tray or data directory.
  final bool phone;

  @override
  Widget build(BuildContext context) {
    final theme = context.bb;
    final prefs = controller.prefs;
    final tray = controller.trayAvailable;
    void set(AppPrefs next) => controller.updatePrefs(next);
    // "Start in the tray" needs Open at login and a tray; the switch is
    // dimmed and the Action disabled together.
    final startInTrayOn = prefs.openAtLogin && tray;
    return Actions(
      actions: {
        SetOpenAtLoginIntent: IntentAction<SetOpenAtLoginIntent>(
          (i, _) => set(prefs.copyWith(openAtLogin: i.on)),
        ),
        SetStartInTrayIntent: IntentAction<SetStartInTrayIntent>(
          (i, _) => set(prefs.copyWith(startInTray: i.on)),
          enabled: (_) => startInTrayOn,
        ),
        SetKeepInTrayIntent: IntentAction<SetKeepInTrayIntent>(
          (i, _) => set(prefs.copyWith(keepInTray: i.on)),
          enabled: (_) => tray,
        ),
      },
      child: SettingsPage(
        title: 'General',
        onBack: onBack,
        backKey: const ValueKey('settings-page-back'),
        children: [
          const SettingsHeading('Appearance'),
          SettingsRow(
            label: 'Theme',
            description: phone ? null : 'System follows the operating system.',
            trailing: SegmentedChoice<ThemeSetting>(
              idPrefix: 'theme',
              options: ThemeSetting.values,
              value: prefs.theme,
              labelOf: (t) => switch (t) {
                ThemeSetting.system => 'System',
                ThemeSetting.light => 'Light',
                ThemeSetting.dark => 'Dark',
              },
              onChanged: (t) => set(prefs.copyWith(theme: t)),
            ),
          ),
          SettingsRow(
            label: 'Turn layout',
            description: phone
                ? null
                : 'How the steps of a finished turn are shown.',
            trailing: SegmentedChoice<TurnLayoutSetting>(
              idPrefix: 'turn-layout',
              options: TurnLayoutSetting.values,
              value: prefs.turnLayout,
              labelOf: (t) => switch (t) {
                TurnLayoutSetting.collapsed => 'Collapsed',
                TurnLayoutSetting.open => 'Open',
              },
              onChanged: (t) => set(prefs.copyWith(turnLayout: t)),
            ),
          ),
          if (!phone) ...[
            const SettingsHeading('Startup', top: Space.xl),
            SettingsRow(
              label: 'Open at login',
              description:
                  'BubblePaw starts with this computer. Remote access only '
                  'works while it is running.',
              trailing: Toggle(
                key: const ValueKey('toggle-open-at-login'),
                value: prefs.openAtLogin,
                intent: SetOpenAtLoginIntent.new,
                label: prefs.openAtLogin ? 'On' : 'Off',
                semanticLabel: 'Open at login',
              ),
            ),
            SettingsRow(
              label: 'Start in the tray',
              description: prefs.openAtLogin
                  ? 'At login, BubblePaw starts hidden in the tray instead of '
                        'opening the window.'
                  : 'Needs Open at login.',
              trailing: Toggle(
                key: const ValueKey('toggle-start-in-tray'),
                value: prefs.effectiveStartInTray,
                intent: SetStartInTrayIntent.new,
                label: prefs.effectiveStartInTray ? 'On' : 'Off',
                semanticLabel: 'Start in the tray',
              ),
            ),
            SettingsRow(
              label: 'Keep running in the tray when the window is closed',
              description: !tray
                  ? 'This system shows no tray icon, so closing the window quits.'
                  : prefs.keepInTray
                  ? 'Closing the window hides it to the tray. Quit from the tray '
                        'menu.'
                  : 'Closing the window quits BubblePaw.',
              trailing: Toggle(
                key: const ValueKey('toggle-keep-in-tray'),
                value: prefs.keepInTray && tray,
                intent: SetKeepInTrayIntent.new,
                label: prefs.keepInTray && tray ? 'On' : 'Off',
                semanticLabel:
                    'Keep running in the tray when the window is closed',
              ),
            ),
            const SettingsHeading('Storage', top: Space.xl),
            _DataDirectoryRow(controller: controller),
          ],
          if (controller.startupFailed)
            Padding(
              padding: const EdgeInsets.only(top: Space.sm),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  'The login entry could not be changed. BubblePaw will not '
                  'start at login until it can.',
                  key: const ValueKey('startup-error'),
                  style: ts(theme.typeScale.ui, theme.dangerInk),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Where the chats are stored. Saved with "Save and restart": the host is
/// opened again on the new directory.
class _DataDirectoryRow extends StatefulWidget {
  const _DataDirectoryRow({required this.controller});

  final HostController controller;

  @override
  State<_DataDirectoryRow> createState() => _DataDirectoryRowState();
}

class _DataDirectoryRowState extends State<_DataDirectoryRow> {
  late final TextEditingController _text;
  String? _error;

  String get _stored => widget.controller.formConfig.dataDirectory;

  @override
  void initState() {
    super.initState();
    _text = TextEditingController(text: _stored)..addListener(_changed);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

  bool get _dirty => _text.text.trim() != _stored;

  void _save() {
    final typed = _text.text.trim();
    if (typed.isEmpty) {
      setState(() => _error = 'Enter the data directory to continue.');
      return;
    }
    setState(() => _error = null);
    unawaited(widget.controller.setDataDirectory(typed));
  }

  void _cancel() {
    setState(() {
      _error = null;
      _text.text = _stored;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.bb;
    return Actions(
      actions: {
        SaveDataDirectoryIntent: IntentAction<SaveDataDirectoryIntent>(
          (_, _) => _save(),
        ),
        CancelDataDirectoryIntent: IntentAction<CancelDataDirectoryIntent>(
          (_, _) => _cancel(),
        ),
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SettingsRow(
            label: 'Data directory',
            description:
                'Where this app’s chats are stored. Do not share it with '
                'another BubblePaw host.',
            stack: true,
            trailing: SettingsField(
              controller: _text,
              mono: true,
              fieldKey: const ValueKey('settings-data'),
              onSubmitted: (_) => _save(),
            ),
          ),
          if (_error != null) ...[
            const Gap(Space.sm),
            Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                key: const ValueKey('settings-error'),
                style: ts(theme.typeScale.ui, theme.dangerInk),
              ),
            ),
          ],
          if (_dirty) ...[
            const Gap(Space.lg),
            Row(
              children: [
                const PrimaryButton(
                  key: ValueKey('settings-save'),
                  label: 'Save and restart',
                  size: ControlSize.lg,
                  intent: SaveDataDirectoryIntent(),
                ),
                const Gap(Space.sm),
                const SecondaryButton(
                  key: ValueKey('settings-cancel'),
                  label: 'Cancel',
                  size: ControlSize.lg,
                  intent: CancelDataDirectoryIntent(),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
