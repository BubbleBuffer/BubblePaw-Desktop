// The rail's workspace menu: recent workspaces and "Open folder…". Drawn as a
// popup under the rail header.

import 'package:bb_ui/chat.dart';
import 'package:bb_ui/bb_ui.dart';
import 'package:flutter/widgets.dart';

import '../app_tokens.dart';
import '../config.dart';
import 'workspace_menu_intents.dart';

/// One host in the switcher: this computer (id null) or a saved host.
class HostChoice {
  const HostChoice({
    required this.id,
    required this.name,
    required this.state,
    required this.dot,
    required this.selected,
  });

  /// Null for this computer.
  final String? id;
  final String name;

  /// "Running", "Online · Relay", "Offline".
  final String state;

  /// Whether the dot is lit.
  final bool dot;
  final bool selected;
}

/// What the switcher lists besides workspaces: the hosts, listened to so
/// the answers that arrive after it opened show.
class HostMenu {
  const HostMenu({
    required this.listenable,
    required this.choices,
    required this.onPick,
    required this.onAdd,
  });

  final Listenable listenable;
  final List<HostChoice> Function() choices;

  /// Opens a host; null opens this computer.
  final void Function(String? id) onPick;
  final VoidCallback onAdd;
}

/// Opens the menu over [context]'s navigator. Picking a workspace calls
/// [onPick] with its path; "Open folder…" calls [onOpenFolder]. The menu closes
/// first in both cases.
Future<void> showWorkspaceMenu(
  BuildContext context, {
  required String current,
  required List<String> workspaces,
  required ValueChanged<String> onPick,
  required VoidCallback onOpenFolder,
  HostMenu? hosts,
}) => Navigator.of(context).push<void>(
  RawDialogRoute<void>(
    barrierDismissible: true,
    barrierLabel: 'Close the workspace menu',
    barrierColor: null,
    pageBuilder: (context, animation, secondary) => WorkspaceMenu(
      current: current,
      workspaces: workspaces,
      hosts: hosts == null
          ? null
          : HostMenu(
              listenable: hosts.listenable,
              choices: hosts.choices,
              onPick: (id) {
                Navigator.of(context).pop();
                hosts.onPick(id);
              },
              onAdd: () {
                Navigator.of(context).pop();
                hosts.onAdd();
              },
            ),
      onPick: (path) {
        Navigator.of(context).pop();
        onPick(path);
      },
      onOpenFolder: () {
        Navigator.of(context).pop();
        onOpenFolder();
      },
    ),
  ),
);

class WorkspaceMenu extends StatelessWidget {
  const WorkspaceMenu({
    super.key,
    required this.current,
    required this.workspaces,
    required this.onPick,
    required this.onOpenFolder,
    this.hosts,
  });

  /// The hosts group; null for none.
  final HostMenu? hosts;
  final String current;
  final List<String> workspaces;
  final ValueChanged<String> onPick;
  final VoidCallback onOpenFolder;

  @override
  Widget build(BuildContext context) {
    final theme = context.bb;
    final menu = hosts;
    return Actions(
      actions: {
        PickWorkspaceIntent: IntentAction<PickWorkspaceIntent>(
          (i, _) => onPick(i.path),
        ),
        OpenFolderIntent: IntentAction<OpenFolderIntent>(
          (_, _) => onOpenFolder(),
        ),
        if (menu != null)
          PickHostIntent: IntentAction<PickHostIntent>(
            (i, _) => menu.onPick(i.id),
          ),
        if (menu != null)
          AddHostIntent: IntentAction<AddHostIntent>((_, _) => menu.onAdd()),
      },
      child: Align(
        alignment: Alignment.topLeft,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.sm,
            Space.xxxl,
            Space.sm,
            Space.sm,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: MenuSizes.workspaceMenu.min,
              maxWidth: MenuSizes.workspaceMenu.max,
            ),
            child: Semantics(
              container: true,
              label: menu == null ? 'Workspaces' : 'Hosts and workspaces',
              child: DecoratedBox(
                decoration: BlockDecoration(
                  color: theme.surface,
                  border: Border.all(color: theme.seam),
                  borderRadius: context.shape.panel,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: Space.xxs),
                  // A low window or many hosts: the rows scroll.
                  child: SingleChildScrollView(
                    child: menu == null
                        ? _body(theme, const [])
                        : ListenableBuilder(
                            listenable: menu.listenable,
                            builder: (context, _) =>
                                _body(theme, menu.choices(), menu: menu),
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _divider(BbTheme theme) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Space.xxs),
    child: HLine(color: theme.seam),
  );

  Widget _body(BbTheme theme, List<HostChoice> choices, {HostMenu? menu}) {
    // A saved host shows all of its projects; the workspaces are this
    // computer's.
    final remoteOpen = choices.any((c) => c.id != null && c.selected);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (menu != null) ...[
          for (var i = 0; i < choices.length; i++)
            MenuItem(
              key: ValueKey('host-menu-item-${choices[i].id ?? 'local'}'),
              label: choices[i].name,
              detail: choices[i].state,
              leading: _statusDot(theme, choices[i].dot),
              selected: choices[i].selected,
              trailing: choices[i].selected ? _openTag(theme) : null,
              intent: PickHostIntent(choices[i].id),
            ),
          MenuItem(
            key: const ValueKey('host-menu-add'),
            label: 'Add a host',
            icon: Ico.plus,
            intent: const AddHostIntent(),
          ),
          if (!remoteOpen) _divider(theme),
        ],
        if (!remoteOpen) ...[
          for (var i = 0; i < workspaces.length; i++)
            MenuItem(
              key: ValueKey('workspace-menu-item-$i'),
              label: workspaceFolderName(workspaces[i]),
              detail: workspaces[i],
              selected: workspaces[i] == current,
              trailing: workspaces[i] == current ? _openTag(theme) : null,
              intent: PickWorkspaceIntent(workspaces[i]),
            ),
          if (workspaces.isNotEmpty) _divider(theme),
          MenuItem(
            key: const ValueKey('workspace-menu-open-folder'),
            label: 'Open folder…',
            intent: const OpenFolderIntent(),
          ),
        ],
      ],
    );
  }
}

Widget _statusDot(BbTheme theme, bool lit) => DecoratedBox(
  decoration: BoxDecoration(
    color: lit ? theme.constructiveInk : theme.faint,
    shape: BoxShape.circle,
  ),
  child: const SizedBox.square(dimension: Sizes.dot),
);

Widget _openTag(BbTheme theme) => Text(
  'Open',
  style: ts(theme.typeScale.uiSmall, theme.muted, weight: Weight.regular),
);

/// The phone's host switcher: a sheet from the bottom with the saved hosts
/// and "Add a host". Picking a host or adding one closes it first.
Future<void> showHostSheet(BuildContext context, {required HostMenu hosts}) =>
    Navigator.of(context).push<void>(
      RawDialogRoute<void>(
        barrierDismissible: true,
        barrierLabel: 'Close the host menu',
        barrierColor: context.bb.colors.overlay,
        // The close button sends DismissIntent; the route answers it.
        pageBuilder: (context, animation, secondary) => RouteDismissActions(
          child: HostSheet(
            hosts: HostMenu(
              listenable: hosts.listenable,
              choices: hosts.choices,
              onPick: (id) {
                Navigator.of(context).pop();
                hosts.onPick(id);
              },
              onAdd: () {
                Navigator.of(context).pop();
                hosts.onAdd();
              },
            ),
          ),
        ),
      ),
    );

class HostSheet extends StatelessWidget {
  const HostSheet({super.key, required this.hosts});

  final HostMenu hosts;

  @override
  Widget build(BuildContext context) {
    final theme = context.bb;
    final radius = context.shape.panel.copyWith(
      bottomLeft: Radius.zero,
      bottomRight: Radius.zero,
    );
    return Actions(
      actions: {
        PickHostIntent: IntentAction<PickHostIntent>(
          (i, _) => hosts.onPick(i.id),
        ),
        AddHostIntent: IntentAction<AddHostIntent>((_, _) => hosts.onAdd()),
      },
      child: Container(
        alignment: Alignment.bottomCenter,
        padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
        child: Semantics(
          container: true,
          explicitChildNodes: true,
          scopesRoute: true,
          namesRoute: true,
          label: 'Hosts',
          child: DecoratedBox(
            decoration: BlockDecoration(
              color: theme.surface,
              borderRadius: radius,
              border: Border(top: BorderSide(color: theme.seam)),
            ),
            child: Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.paddingOf(context).bottom + Space.sm,
              ),
              child: ListenableBuilder(
                listenable: hosts.listenable,
                builder: (context, _) => Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        Space.lg,
                        Space.sm,
                        Space.sm,
                        Space.xxs,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Semantics(
                              header: true,
                              child: Text(
                                'Hosts',
                                style: ts(
                                  theme.typeScale.h2,
                                  theme.ink,
                                  weight: Weight.strong,
                                ),
                              ),
                            ),
                          ),
                          Button.icon(
                            Ico.close,
                            key: const ValueKey('host-sheet-close'),
                            semanticLabel: 'Close',
                            intent: const DismissIntent(),
                          ),
                        ],
                      ),
                    ),
                    // The title and Close stay; the hosts scroll.
                    Flexible(
                      child: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final choice in hosts.choices())
                              SheetItem(
                                key: ValueKey(
                                  'host-menu-item-${choice.id ?? 'local'}',
                                ),
                                label: choice.name,
                                detail: choice.state,
                                leading: _statusDot(theme, choice.dot),
                                selected: choice.selected,
                                intent: PickHostIntent(choice.id),
                              ),
                            SheetItem(
                              key: const ValueKey('host-menu-add'),
                              label: 'Add a host',
                              icon: Ico.plus,
                              intent: const AddHostIntent(),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
