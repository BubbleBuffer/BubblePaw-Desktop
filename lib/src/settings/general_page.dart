// General: theme, how finished turns are shown, and what happens at login and
// when the window closes. The page is a description (`generalSurface`) that
// the kit draws; every control comes back as one `SurfaceIntent`.

import 'dart:async';

import 'package:bb_ui/bb_ui.dart';
import 'package:bb_ui/surface.dart';
import 'package:flutter/widgets.dart';

import '../host_controller.dart';
import '../preferences.dart';
import 'settings_widgets.dart';

/// The line the section list shows under "General".
String themeSummary(ThemeSetting theme) => switch (theme) {
  ThemeSetting.system => 'System theme',
  ThemeSetting.light => 'Light theme',
  ThemeSetting.dark => 'Dark theme',
};

/// What the General page shows. The phone has no startup, tray or data
/// directory, and no helper lines.
Surface generalSurface(HostController controller, {bool phone = false}) {
  final prefs = controller.prefs;
  final tray = controller.trayAvailable;
  final keepInTray = prefs.keepInTray && tray;
  RowNode toggle(
    String id,
    String label,
    String description, {
    required bool value,
    bool enabled = true,
  }) => RowNode(
    label: label,
    description: description,
    trailing: ToggleNode(
      id: 'toggle-$id',
      value: value,
      label: value ? 'On' : 'Off',
      name: label,
      enabled: enabled,
    ),
  );
  return Surface(
    title: 'General',
    children: [
      SectionNode(
        title: 'Appearance',
        children: [
          RowNode(
            label: 'Theme',
            description: phone ? null : 'System follows the operating system.',
            trailing: ChoiceNode(
              id: 'theme',
              value: prefs.theme.name,
              options: const [
                ChoiceOption(value: 'system', label: 'System'),
                ChoiceOption(value: 'light', label: 'Light'),
                ChoiceOption(value: 'dark', label: 'Dark'),
              ],
              style: ChoiceStyle.segmented,
            ),
          ),
          RowNode(
            label: 'Turn layout',
            description: phone
                ? null
                : 'How the steps of a finished turn are shown.',
            trailing: ChoiceNode(
              id: 'turn-layout',
              value: prefs.turnLayout.name,
              options: const [
                ChoiceOption(value: 'collapsed', label: 'Collapsed'),
                ChoiceOption(value: 'open', label: 'Open'),
              ],
              style: ChoiceStyle.segmented,
            ),
          ),
          // The phone's home is where the mascot lives.
          if (phone)
            RowNode(
              label: 'Mascot',
              trailing: ChoiceNode(
                id: 'mascot',
                value: prefs.mascot.name,
                options: const [
                  ChoiceOption(value: 'automatic', label: 'Automatic'),
                  ChoiceOption(value: 'bubbles', label: 'Bubbles'),
                  ChoiceOption(value: 'baron', label: 'Baron'),
                ],
                style: ChoiceStyle.segmented,
              ),
            ),
        ],
      ),
      if (!phone) ...[
        SectionNode(
          title: 'Startup',
          children: [
            toggle(
              'open-at-login',
              'Open at login',
              'BubblePaw starts with this computer. Remote access only works '
                  'while it is running.',
              value: prefs.openAtLogin,
            ),
            toggle(
              'start-in-tray',
              'Start in the tray',
              prefs.openAtLogin
                  ? 'At login, BubblePaw starts hidden in the tray instead of '
                        'opening the window.'
                  : 'Needs Open at login.',
              value: prefs.effectiveStartInTray,
              enabled: prefs.openAtLogin && tray,
            ),
            toggle(
              'keep-in-tray',
              'Keep running in the tray when the window is closed',
              !tray
                  ? 'This system shows no tray icon, so closing the window '
                        'quits.'
                  : keepInTray
                  ? 'Closing the window hides it to the tray. Quit from the '
                        'tray menu.'
                  : 'Closing the window quits BubblePaw.',
              value: keepInTray,
              enabled: tray,
            ),
          ],
        ),
        SectionNode(
          title: 'Storage',
          children: [
            RowNode(
              label: 'Data directory',
              description:
                  'Where this app’s chats are stored. Do not share it with '
                  'another BubblePaw host.',
              stacked: true,
              // Saving opens the host again on the new directory.
              trailing: FieldNode(
                id: 'settings-data',
                value: controller.formConfig.dataDirectory,
                mono: true,
                required: 'Enter the data directory to continue.',
                save: 'Save and restart',
              ),
            ),
          ],
        ),
      ],
      if (controller.startupFailed)
        const TextNode(
          text:
              'The login entry could not be changed. BubblePaw will not start '
              'at login until it can.',
          tone: TextTone.danger,
        ),
    ],
  );
}

class GeneralPage extends StatelessWidget {
  const GeneralPage({
    super.key,
    required this.controller,
    this.onBack,
    this.phone = false,
  });

  final HostController controller;
  final VoidCallback? onBack;
  final bool phone;

  void _changed(SurfaceIntent intent) {
    final prefs = controller.prefs;
    final next = switch ((intent.id, intent.value)) {
      ('theme', final String name) => prefs.copyWith(
        theme: ThemeSetting.values.byName(name),
      ),
      ('turn-layout', final String name) => prefs.copyWith(
        turnLayout: TurnLayoutSetting.values.byName(name),
      ),
      ('mascot', final String name) => prefs.copyWith(
        mascot: MascotSetting.values.byName(name),
      ),
      ('toggle-open-at-login', final bool on) => prefs.copyWith(
        openAtLogin: on,
      ),
      ('toggle-start-in-tray', final bool on) => prefs.copyWith(
        startInTray: on,
      ),
      ('toggle-keep-in-tray', final bool on) => prefs.copyWith(keepInTray: on),
      _ => null,
    };
    if (next != null) controller.updatePrefs(next);
    if ((intent.id, intent.value) case ('settings-data', final String path)) {
      unawaited(controller.setDataDirectory(path));
    }
  }

  @override
  Widget build(BuildContext context) => Actions(
    actions: {
      SurfaceIntent: IntentAction<SurfaceIntent>((i, _) => _changed(i)),
    },
    child: SettingsPage(
      title: 'General',
      onBack: onBack,
      backKey: const ValueKey('settings-page-back'),
      children: [SurfaceView(generalSurface(controller, phone: phone))],
    ),
  );
}
