// The phone's home when no host is open: the host menu and Settings, the
// mascot, and a title with the one button that gets a host open. With a host open the chat list is home instead (the
// workbench); this is only the empty state.

import 'dart:async';

import 'package:bb_mascots/bb_mascots.dart';
import 'package:bb_ui/chat.dart';
import 'package:bb_ui/bb_ui.dart';
import 'package:flutter/widgets.dart';

import '../app_tokens.dart';
import '../preferences.dart';
import 'screen_intents.dart';
import 'workspace_menu.dart';

class PhoneHome extends StatelessWidget {
  const PhoneHome({
    super.key,
    required this.hostMenu,
    required this.onSettings,
    required this.onAddHost,
    this.hasHosts = false,
    this.opening = false,
    this.mascot = MascotSetting.automatic,
  });

  final HostMenu? hostMenu;
  final VoidCallback onSettings;

  /// Opens the Add a host screen.
  final VoidCallback onAddHost;

  /// Hosts are saved, but none is open (it did not answer, or none was tried).
  final bool hasHosts;

  /// A host is being connected to.
  final bool opening;

  final MascotSetting mascot;

  void _chooseHost(BuildContext context) {
    final menu = hostMenu;
    if (menu != null) unawaited(showHostSheet(context, hosts: menu));
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.bb;
    final menu = hostMenu;
    // Null is the one that fits the theme.
    final cat = switch (mascot) {
      MascotSetting.automatic => null,
      MascotSetting.bubbles => Mascot.bubbles,
      MascotSetting.baron => Mascot.baron,
    };
    final title = opening
        ? 'Opening the host'
        : hasHosts
        ? 'No host is open'
        : 'No host yet';
    return ColoredBox(
      color: theme.canvas,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.sm,
                Space.xxs,
                Space.sm,
                Space.xxs,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      button: true,
                      label: hasHosts ? 'Hosts' : 'Add a host',
                      excludeSemantics: true,
                      onTap: menu == null
                          ? null
                          : () => showHostSheet(context, hosts: menu),
                      child: Hover(
                        key: const ValueKey('phone-host-button'),
                        onTap: menu == null
                            ? null
                            : () => showHostSheet(context, hosts: menu),
                        borderRadius: Radii.ctl,
                        lift: 0,
                        padding: const EdgeInsets.symmetric(
                          horizontal: Space.sm,
                        ),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: ControlSize.xxl.height,
                          ),
                          child: Row(
                            children: [
                              Icon20(
                                Ico.monitor,
                                size: IconSize.md,
                                color: theme.muted,
                              ),
                              const Gap(Space.md),
                              Expanded(
                                child: Text(
                                  hasHosts ? 'No host' : 'Add a host',
                                  style: ts(
                                    theme.typeScale.ui,
                                    theme.ink,
                                    weight: Weight.strong,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Icon20(
                                Ico.chevronDown,
                                size: IconSize.sm,
                                color: theme.muted,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Semantics(
                    button: true,
                    label: 'Settings',
                    excludeSemantics: true,
                    onTap: onSettings,
                    child: Hover(
                      key: const ValueKey('phone-settings'),
                      onTap: onSettings,
                      borderRadius: Radii.ctl,
                      lift: 0,
                      child: SizedBox.square(
                        dimension: ControlSize.xxl.height,
                        child: Center(
                          child: Icon20(
                            Ico.settings,
                            size: IconSize.lg,
                            color: theme.muted,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(Space.xl),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Gives way first when the screen is short.
                      Flexible(
                        child: Align(
                          heightFactor: 1,
                          child: MascotView(
                            key: const ValueKey('phone-home-mascot'),
                            mascot: cat,
                            size: MascotSizes.home,
                            semanticLabel: switch (cat ??
                                Mascot.fitting(
                                  dark: theme.brightness == Brightness.dark,
                                )) {
                              Mascot.bubbles => 'Bubbles',
                              Mascot.baron => 'Baron',
                            },
                          ),
                        ),
                      ),
                      const Gap(Space.lg),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          title,
                          key: const ValueKey('phone-home-message'),
                          textAlign: TextAlign.center,
                          style: ts(
                            theme.typeScale.h2,
                            theme.ink,
                            weight: Weight.strong,
                          ),
                        ),
                      ),
                      if (!opening) ...[
                        const Gap(Space.lg),
                        Actions(
                          actions: {
                            PhoneHomeActionIntent:
                                IntentAction<PhoneHomeActionIntent>(
                                  (_, _) => hasHosts
                                      ? _chooseHost(context)
                                      : onAddHost(),
                                ),
                          },
                          child: Button.primary(
                            key: const ValueKey('phone-home-action'),
                            label: hasHosts ? 'Choose a host' : 'Add a host',
                            intent: const PhoneHomeActionIntent(),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
