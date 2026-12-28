// The window at every size: what is typed, the focus and the scroll position
// stay, and no page overflows (the kit's docs/layout.md has the rules).

import 'dart:io';

import 'package:bb_ui/bb_ui.dart' show Button, DialogButtons;
import 'package:bb_ui/chat.dart' show AgentComposer;
import 'package:bb_ui_testing/bb_ui_testing.dart';
import 'package:bubblepaw_desktop/src/app.dart';
import 'package:bubblepaw_desktop/src/core/host_settings.dart';
import 'package:bubblepaw_desktop/src/host_controller.dart';
import 'package:bubblepaw_desktop/src/platform/download.dart';
import 'package:bubblepaw_desktop/src/preferences.dart';
import 'package:bubblepaw_desktop/src/remote/remote_access.dart';
import 'package:bubblepaw_desktop/src/semver.dart';
import 'package:bubblepaw_desktop/src/updates/update_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_remote.dart';
import 'fakes.dart';
import 'local_search_fakes.dart';
import 'remote_chats_fakes.dart';
import 'scenes.dart';
import 'support.dart';
import 'tools_samples.dart';

const _window = Size(1600, 900);

Future<void> _tap(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey(key));
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await settle(tester);
}

Future<void> _settings(WidgetTester tester, String section) async {
  await _tap(tester, 'rail-settings');
  await _tap(tester, 'settings-nav-$section');
}

/// The settings pages, each as a user meets it at its fullest.
typedef _Page = ({
  HostController controller,
  Future<void> Function(WidgetTester tester)? after,
});

_Page _page(String section) {
  switch (section) {
    case 'tools':
      return (
        controller: Played(settings: sampleToolSettings()).controller(),
        after: null,
      );
    case 'mcp':
      // The widest row: a sign-in button beside Edit and the switch.
      return (
        controller: Played(
          settings: sampleMcpSettings(
            servers: [
              sampleMcpServers.first,
              const McpServerStatus(
                name: 'github',
                transport: 'http',
                auth: McpAuthState.expired,
              ),
              ...sampleMcpServers.skip(2),
            ],
          ),
        ).controller(),
        after: null,
      );
    case 'remote':
      // Sharing that stopped offers "Start again" beside its state.
      final host = FakeHostSettings();
      final access = FakeRemoteAccess(hostSettings: host);
      return (
        controller: Played(settings: host, remote: (_) => access).controller(
          prefs: const AppPrefs(shareAtStart: false, deviceName: 'Desktop'),
        ),
        after: (tester) async {
          await _tap(tester, 'toggle-share');
          access.emit(
            const ShareState(
              status: ShareStatus.offline,
              mode: ShareMode.relay,
              lastError: 'could not register at the relay',
              failure: ShareFailure(transport: 'relay', retryAfterSecs: 8),
              devices: 0,
            ),
          );
          await settle(tester);
        },
      );
    default:
      return (controller: Played().controller(), after: null);
  }
}

Future<FakeRemoteAccess> _remote(WidgetTester tester) async {
  final host = FakeHostSettings();
  final access = FakeRemoteAccess(hostSettings: host);
  await pumpApp(
    tester,
    Played(settings: host, remote: (_) => access).controller(
      prefs: const AppPrefs(shareAtStart: false, deviceName: 'Desktop'),
    ),
    size: _window,
  );
  await _settings(tester, 'remote');
  return access;
}

/// Each kind of footer: a status beside two buttons, the longest labels, a
/// button on the other side, and the update dialog, which is not a route.
final _dialogs = <(String, Future<void> Function(WidgetTester tester))>[
  (
    'Pair a device',
    (tester) async {
      await _remote(tester);
      await _tap(tester, 'toggle-share');
      await _tap(tester, 'remote-pair');
      await _tap(tester, 'pair-continue');
    },
  ),
  (
    'Regenerate device key',
    (tester) async {
      await _remote(tester);
      await _tap(tester, 'remote-manage-key');
      await _tap(tester, 'key-regenerate');
    },
  ),
  (
    'Edit an MCP server',
    (tester) async {
      await pumpApp(
        tester,
        Played(settings: sampleMcpSettings()).controller(),
        size: _window,
      );
      await _settings(tester, 'mcp');
      await _tap(tester, 'server-edit-filesystem');
    },
  ),
  (
    'Update available',
    (tester) async {
      final updates =
          UpdateController(
            fetcher: const OfflineFetcher(),
            downloads: Directory('/nonexistent/bubblepaw-updates'),
            installer: FakeInstaller(canInstall: true),
            platform: 'windows-x64',
            current: SemVer(0, 1, 0),
          )..debugShow(
            UpdateAvailable(
              UpdateManifest(
                channel: UpdateChannel.stable,
                version: SemVer(0, 2, 0),
                publishedAt: DateTime.utc(2026, 10, 29, 8),
                notesUrl: Uri.parse('https://example.test/notes/0.2.0'),
                assets: const {},
              ),
            ),
            dialog: true,
          );
      await pumpApp(
        tester,
        HostController(
          store: MemoryConfigStore(sampleConfig),
          starter: Played(version: '0.3.1').start,
          updates: updates,
        ),
        size: _window,
      );
    },
  ),
];

void main() {
  testWidgets('an edited settings page stays as it is', (tester) async {
    await pumpApp(
      tester,
      Played(settings: sampleToolSettings()).controller(),
      size: _window,
    );
    await _settings(tester, 'tools');
    await _tap(tester, 'toolset-no-web');
    final name = find.descendant(
      of: find.byKey(const ValueKey('toolset-name')),
      matching: find.byType(EditableText),
      matchRoot: true,
    );
    await tester.enterText(name, 'harbour');
    final scroll = tester
        .state<ScrollableState>(
          find.ancestor(of: name, matching: find.byType(Scrollable)).first,
        )
        .position;
    scroll.jumpTo(40);
    await settle(tester);
    await expectSurvivesResize(
      tester,
      keeps: {
        'the name': () => tester.widget<EditableText>(name).controller.text,
        'the scroll position': () =>
            Scrollable.of(tester.element(name)).position.pixels.roundToDouble(),
      },
    );
  });

  testWidgets('a saved host keeps the message and the focus', (tester) async {
    final fixture = RemoteFixture(context: true);
    final controller = fixture.controller();
    addTearDown(controller.close);
    await pumpApp(tester, controller, size: _window);
    await tester.runAsync(() => controller.openRemoteHost(fixture.host.id));
    await settle(tester);
    final composer = find.descendant(
      of: find.byType(AgentComposer),
      matching: find.byType(EditableText),
    );
    await tester.enterText(composer, 'Look at the harbour first');
    await settle(tester);
    await expectSurvivesResize(
      tester,
      keeps: {
        'the message': () =>
            tester.widget<EditableText>(composer).controller.text,
      },
      reachable: {'the composer': composer},
    );

    // An open Context pane gives way to the chat, and comes back.
    await tester.tap(find.text('38% context'));
    await settle(tester);
    bool pane() =>
        find.text('Compacted memory').hitTestable().evaluate().isNotEmpty;
    expect(pane(), isTrue);
    await tester.showKeyboard(composer);
    await expectSurvivesResize(
      tester,
      keeps: {
        'the message': () =>
            tester.widget<EditableText>(composer).controller.text,
      },
      returns: {'the pane': pane},
      reachable: {'the composer': composer},
      arrangement: pane,
    );
  });

  for (final (name, open) in _dialogs) {
    testWidgets('$name fits a small window with large text', (tester) async {
      await open(tester);
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      addTearDown(tester.view.resetViewInsets);
      for (final (size, keyboard) in const [
        (Size(360, 480), 0.0),
        (Size(360, 480), 200.0),
        (Size(780, 360), 0.0),
      ]) {
        tester.view.physicalSize = size;
        tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
        await settle(tester);
        final where = '$size, keyboard $keyboard';
        expect(tester.takeException(), isNull, reason: where);
        final buttons = find.descendant(
          of: find.byType(DialogButtons),
          matching: find.byType(Button),
        );
        expect(buttons, findsWidgets);
        for (var i = 0; i < buttons.evaluate().length; i++) {
          final button = buttons.at(i);
          // Next to a keyboard there may be no room for all of them at once.
          if (keyboard > 0) await tester.ensureVisible(button);
          await tester.pump();
          expect(button.hitTestable(), findsOne, reason: where);
        }
      }
      tester.view.resetViewInsets();
      // Pairing counts down until its dialog closes.
      final close = find.byKey(const ValueKey('dialog-close'));
      if (close.evaluate().isNotEmpty) {
        await tester.tap(close);
        await settle(tester);
      }
    });
  }

  for (final phone in const [false, true]) {
    testWidgets('${phone ? 'the phone' : 'the rail'} reaches every host in a '
        'low window', (tester) async {
      final controller = Played(
        hostLinks: FakeHostLinks(
          hosts: [
            for (var i = 0; i < 12; i++)
              fakeSavedHost(id: 'host-$i', label: 'Studio $i'),
          ],
        ),
      ).controller(localHost: !phone);
      addTearDown(controller.close);
      await pumpApp(tester, controller, size: const Size(780, 360));
      final rail = find.byKey(const ValueKey('rail-show'));
      if (rail.evaluate().isNotEmpty) await _tap(tester, 'rail-show');
      await tester.tap(
        phone
            ? find.byKey(const ValueKey('phone-host-button'))
            : find.text('project').first,
      );
      await settle(tester);
      expect(tester.takeException(), isNull);
      for (final key in const ['host-menu-item-host-0', 'host-menu-add']) {
        final row = find.byKey(ValueKey(key));
        await tester.ensureVisible(row);
        await tester.pump();
        expect(row.hitTestable(), findsOne, reason: key);
      }
    });
  }

  for (final section in const [
    'general',
    'models',
    'tools',
    'mcp',
    'skills',
    'trust',
    'remote',
    'feedback',
    'about',
  ]) {
    testWidgets('Settings, $section fits every window', (tester) async {
      final page = _page(section);
      await pumpApp(tester, page.controller, size: _window);
      await _settings(tester, section);
      await page.after?.call(tester);
      await expectSurvivesResize(tester, step: 40, keepsFocus: false);
    });
  }

  testWidgets('Ctrl+K opens the list by the room the page has', (tester) async {
    tester.view.physicalSize = _window;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = LocalFixture().controller();
    addTearDown(controller.close);
    // A narrow page in a wide window.
    await tester.pumpWidget(
      Align(
        alignment: Alignment.centerLeft,
        child: SizedBox(
          width: narrow.width,
          child: BubblePawApp(
            controller: controller,
            feedback: TestFeedback(controller),
          ),
        ),
      ),
    );
    await tester.runAsync(controller.init);
    await settle(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await settle(tester);
    expect(
      find.byKey(const ValueKey('chat-search-field')).hitTestable(),
      findsOneWidget,
    );
  });
}
