@Tags(['golden'])
library;

// The phone states at 412x915 (a Pixel 8 Pro) with its status and gesture
// bars, light and dark, at touch density as the phone build runs. New goldens come from the workflow_dispatch run of the
// CI workflow (fix.patch), like the others.

import 'package:bb_ui/chat_model.dart';
import 'package:bb_ui/chat_fake.dart';
import 'package:bb_ui/bb_ui.dart' show Density;
import 'package:bubblepaw_desktop/src/core/host_settings.dart';
import 'package:bubblepaw_desktop/src/host_controller.dart';
import 'package:bubblepaw_desktop/src/app.dart';
import 'package:bubblepaw_desktop/src/search/chat_search.dart'
    show searchDebounce;
import 'package:bubblepaw_desktop/src/remote/host_links.dart';
import 'package:bubblepaw_desktop/src/remote/link_scanner.dart';
import 'package:bubblepaw_desktop/src/scripted.dart' show playedScript;
import 'package:bubblepaw_desktop/src/remote/remote_chats.dart'
    show RemoteBackend;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_remote.dart';
import 'fakes.dart';
import 'remote_chats_fakes.dart';
import 'tools_samples.dart';
import 'scenes.dart';
import 'support.dart';

const _phone = Size(412, 915);
const _bars = FakeViewPadding(top: 48, bottom: 24);
const _link = 'bubblepaw://pair?v=1&code=K7M2QX9PD4';

Future<void> _tap(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey(key));
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await settle(tester);
}

typedef _Scene = ({
  List<SavedHostEntry> hosts,
  bool failOpen,
  HostSettings? settings,
  Future<void> Function(WidgetTester tester, FakeHostLinks links)? after,
});

HostController _controller(
  FakeHostLinks links,
  bool failOpen,
  HostSettings? settings,
) => Played(hostLinks: links).controller(
  localHost: false,
  phoneAccess: (_) => FakeRemoteAccess(),
  remoteStarter: (links, id) async {
    if (failOpen) {
      throw const HostLinkError(
        kind: HostLinkErrorKind.unreachable,
        message: 'unreachable',
      );
    }
    return RemoteFixture().start(links, id, settings: settings);
  },
);

/// A saved host that lists the providers of [sampleKeyProviders].
class _KeyedBackend extends ListedBackend {
  _KeyedBackend(super.chats);

  @override
  KitCapabilities get capabilities => KitCapabilities([
    KitCapability.send,
    KitCapability.cancel,
    KitCapability.createChat,
    KitCapability.approve,
    KitCapability.providers,
  ]);

  @override
  Future<ProviderSetup> listProviders() async => sampleKeyProviders;
}

void main() {
  tearDown(() => linkScanner = null);
  final maya = fakeSavedHost(lastConnected: 1700000100);
  final scenes = <String, _Scene>{
    'phone-no-host': (
      hosts: const [],
      failOpen: false,
      settings: null,
      after: null,
    ),
    'phone-chats': (
      hosts: [maya],
      failOpen: false,
      settings: null,
      after: null,
    ),
    'phone-chats-search': (
      hosts: [maya],
      failOpen: false,
      settings: null,
      after: (tester, _) async {
        await tester.enterText(
          find.byKey(const ValueKey('chat-search-field')),
          'the',
        );
        await tester.pump(searchDebounce);
        await settle(tester);
        FocusManager.instance.primaryFocus?.unfocus();
        await settle(tester);
      },
    ),
    'phone-chat-open': (
      hosts: [maya],
      failOpen: false,
      settings: null,
      after: (tester, _) => _tap(tester, 'needs-row-c1'),
    ),
    'phone-files-list': (
      hosts: [maya],
      failOpen: false,
      settings: null,
      after: (tester, _) => _tap(tester, 'rail-files'),
    ),
    'phone-files-open': (
      hosts: [maya],
      failOpen: false,
      settings: null,
      after: (tester, _) async {
        await _tap(tester, 'rail-files');
        await tester.tap(find.text('README.md'));
        await settle(tester);
      },
    ),
    'phone-files-editing': (
      hosts: [maya],
      failOpen: false,
      settings: null,
      after: (tester, _) async {
        await _tap(tester, 'rail-files');
        await tester.tap(find.text('README.md'));
        await settle(tester);
        await _tap(tester, 'files-edit');
      },
    ),
    'phone-open-failed': (
      hosts: [maya],
      failOpen: true,
      settings: null,
      after: null,
    ),
    'phone-host-menu': (
      hosts: [maya],
      failOpen: true,
      settings: null,
      after: (tester, _) => _tap(tester, 'phone-host-button'),
    ),
    'phone-settings': (
      hosts: [maya],
      failOpen: false,
      settings: null,
      after: (tester, _) => _tap(tester, 'rail-settings'),
    ),
    'phone-remote-access': (
      hosts: [maya],
      failOpen: true,
      settings: null,
      after: (tester, _) async {
        await _tap(tester, 'phone-settings');
        await _tap(tester, 'settings-nav-remote');
      },
    ),
    'phone-add-host': (
      hosts: const [],
      failOpen: false,
      settings: null,
      after: (tester, _) async {
        // The camera is there: scanning is the way, pasting the fallback.
        linkScanner = (_) async => null;
        await _tap(tester, 'phone-settings');
        await _tap(tester, 'settings-nav-remote');
        await _tap(tester, 'hosts-add');
      },
    ),
    'phone-add-host-compare': (
      hosts: const [],
      failOpen: false,
      settings: null,
      after: (tester, _) async {
        await _tap(tester, 'phone-settings');
        await _tap(tester, 'settings-nav-remote');
        await _tap(tester, 'hosts-add');
        await tester.enterText(
          find.byKey(const ValueKey('add-host-link')),
          _link,
        );
        await settle(tester);
        await _tap(tester, 'add-host-connect');
      },
    ),
    for (final page in ['general', 'models', 'tools', 'mcp', 'skills', 'about'])
      'phone-settings-$page': (
        hosts: [maya],
        failOpen: false,
        settings: switch (page) {
          'mcp' => sampleMcpSettings(),
          'models' => FakeHostSettings(values: {'model.main': 'demo/scripted'}),
          _ => sampleToolSettings(),
        },
        after: (tester, _) async {
          await _tap(tester, 'rail-settings');
          await _tap(tester, 'settings-nav-$page');
        },
      ),
  };
  const themes = {'light': Brightness.light, 'dark': Brightness.dark};
  for (final theme in themes.entries) {
    testWidgets('phone-context_${theme.key}', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final controller = Played(hostLinks: FakeHostLinks(hosts: [maya]))
          .controller(
            localHost: false,
            phoneAccess: (_) => FakeRemoteAccess(),
            remoteStarter: (links, id) async {
              final fixture = RemoteFixture(context: true);
              return fixture.start(links, id);
            },
          );
      addTearDown(controller.close);
      await pumpApp(
        tester,
        controller,
        size: _phone,
        brightness: theme.value,
        density: Density.touch,
        bars: _bars,
      );
      for (var i = 0; i < 4; i++) {
        await settle(tester);
      }
      final row = find.byWidgetPredicate((w) {
        final key = w.key;
        if (key is! ValueKey<String>) return false;
        return key.value.startsWith('needs-row-') ||
            key.value.startsWith('rail-row-');
      });
      await tester.tap(row.first);
      await settle(tester);
      final semantics = tester.ensureSemantics();
      final meter = find.bySemanticsLabel(RegExp('Open the context view'));
      await tester.tap(
        meter.evaluate().isNotEmpty
            ? meter
            : find.byKey(const ValueKey('header-workspace')),
      );
      await settle(tester);
      semantics.dispose();
      await expectLater(
        find.byType(BubblePawApp),
        matchesGoldenFile('goldens/phone-context_${theme.key}.png'),
      );
    });
  }
  // Core v0.13.0: the Models page of a saved host and the key dialog.
  const keyScenes = <String, String?>{
    'phone-models-keys': null,
    'phone-models-key-add': 'openrouter',
  };
  for (final scene in keyScenes.entries) {
    for (final theme in themes.entries) {
      testWidgets('${scene.key}_${theme.key}', (tester) async {
        // The running mark breathes; a still mark keeps the picture the same
        // on every run.
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        final host = fakeSavedHost(lastConnected: 1700000100);
        final controller = Played(hostLinks: FakeHostLinks(hosts: [host]))
            .controller(
              localHost: false,
              phoneAccess: (_) => FakeRemoteAccess(),
              remoteStarter: (links, id) async {
                final fixture = RemoteFixture();
                return StartedBackend(
                  RemoteBackend(
                    _KeyedBackend(sampleRemoteChats),
                    fixture.rows,
                    rawRequest: fixture.raw,
                  ),
                  () async {},
                  now: remoteClock,
                  attached: true,
                  remoteRows: fixture.rows,
                  settings: keyedHostSettings(),
                );
              },
            );
        addTearDown(controller.close);
        await pumpApp(
          tester,
          controller,
          size: _phone,
          brightness: theme.value,
          density: Density.touch,
          bars: _bars,
        );
        for (var i = 0; i < 4; i++) {
          await settle(tester);
        }
        await _tap(tester, 'rail-settings');
        await _tap(tester, 'settings-nav-models');
        final open = scene.value;
        if (open != null) {
          await _tap(tester, 'key-button-$open');
          await tester.enterText(
            find.byKey(const ValueKey('key-field')),
            markerKey,
          );
          await settle(tester);
        }
        await expectLater(
          find.byType(BubblePawApp),
          matchesGoldenFile('goldens/${scene.key}_${theme.key}.png'),
        );
      });
    }
  }
  // A chat with content, as a saved host streams it: a question card. (The approval card has no golden: its running dot makes
  // the pixels differ from run to run.)
  final content =
      <String, ({ChatScript Function() script, double keyboard, Size size})>{
        'phone-chat-question': (
          script: mixedQuestionScript,
          keyboard: 0,
          size: _phone,
        ),
        'phone-chat-question-keyboard': (
          script: mixedQuestionScript,
          keyboard: 300,
          size: _phone,
        ),
        // A short screen: the keyboard leaves the chat well under 480 dp.
        'phone-chat-question-keyboard-short': (
          script: mixedQuestionScript,
          keyboard: 300,
          size: Size(412, 640),
        ),
      };
  for (final scene in content.entries) {
    for (final theme in themes.entries) {
      testWidgets('${scene.key}_${theme.key}', (tester) async {
        // The running mark breathes; a still mark keeps the picture the same
        // on every run.
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        final controller = Played(hostLinks: FakeHostLinks(hosts: [maya]))
            .controller(
              localHost: false,
              phoneAccess: (_) => FakeRemoteAccess(),
              remoteStarter: (links, id) async {
                final fixture = RemoteFixture();
                final backend = await playedScript(
                  scripts: [scene.value.script()],
                  capabilities: stdioCapabilities,
                );
                return StartedBackend(
                  RemoteBackend(backend, fixture.rows, rawRequest: fixture.raw),
                  () async {},
                  now: backend.clock.now(),
                  attached: true,
                  remoteRows: fixture.rows,
                );
              },
            );
        addTearDown(controller.close);
        await pumpApp(
          tester,
          controller,
          size: scene.value.size,
          brightness: theme.value,
          density: Density.touch,
          bars: _bars,
        );
        for (var i = 0; i < 4; i++) {
          await settle(tester);
        }
        final row = find.byWidgetPredicate((w) {
          final key = w.key;
          if (key is! ValueKey<String>) return false;
          return key.value.startsWith('needs-row-') ||
              key.value.startsWith('rail-row-');
        });
        await tester.tap(row.first);
        await settle(tester);
        if (scene.value.keyboard > 0) {
          tester.view.viewInsets = FakeViewPadding(
            bottom: scene.value.keyboard,
          );
          await settle(tester);
        }
        await expectLater(
          find.byType(BubblePawApp),
          matchesGoldenFile('goldens/${scene.key}_${theme.key}.png'),
        );
      });
    }
  }
  for (final scene in scenes.entries) {
    for (final theme in themes.entries) {
      final name = '${scene.key}_${theme.key}';
      testWidgets(name, (tester) async {
        // The mascot of the empty home sits still for its picture.
        if (scene.value.hosts.isEmpty ||
            scene.value.failOpen ||
            scene.key.startsWith('phone-files')) {
          tester.platformDispatcher.accessibilityFeaturesTestValue =
              const FakeAccessibilityFeatures(disableAnimations: true);
          addTearDown(
            tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
          );
        }
        final links = FakeHostLinks(hosts: scene.value.hosts);
        final controller = _controller(
          links,
          scene.value.failOpen,
          scene.value.settings,
        );
        addTearDown(controller.close);
        await pumpApp(
          tester,
          controller,
          size: _phone,
          brightness: theme.value,
          density: Density.touch,
          bars: _bars,
        );
        for (var i = 0; i < 4; i++) {
          await settle(tester);
        }
        await scene.value.after?.call(tester, links);
        await expectLater(
          find.byType(BubblePawApp),
          matchesGoldenFile('goldens/$name.png'),
        );
      });
    }
  }
}
