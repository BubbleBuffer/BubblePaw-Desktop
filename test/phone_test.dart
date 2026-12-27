// The phone app: a remote-only client (no host of its own). Widget tests at
// 375x812 against fake host links, a scripted backend per host and a fake
// device key.

import 'package:bb_files/bb_files.dart';
import 'package:bb_files/testing.dart';
import 'package:bb_ui/chat_fake.dart';
import 'package:bb_ui/bb_ui.dart' show Density;
import 'package:bb_ui/motion.dart' show MotionArtView;
import 'package:bubblepaw_desktop/src/core/host_settings.dart';
import 'package:bubblepaw_desktop/src/host_controller.dart';
import 'package:bubblepaw_desktop/src/platform/phone_services.dart';
import 'package:bubblepaw_desktop/src/preferences.dart';
import 'package:bubblepaw_desktop/src/remote/host_links.dart';
import 'package:bubblepaw_desktop/src/remote/link_scanner.dart';
import 'package:bubblepaw_desktop/src/remote/remote_chats.dart'
    show RemoteBackend;
import 'package:bubblepaw_desktop/src/screens/mascot.dart' show Mascot;
import 'package:bubblepaw_desktop/src/scripted.dart' show playedScript;
import 'package:flutter/gestures.dart' show kLongPressTimeout;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import 'fake_remote.dart';
import 'fakes.dart';
import 'remote_chats_fakes.dart';
import 'scenes.dart';
import 'support.dart';
import 'tools_samples.dart';

const phone = Size(375, 812);
const _link = 'bubblepaw://pair?v=1&code=K7M2QX9PD4';

final _maya = fakeSavedHost(lastConnected: 1700000100);
final _studio = fakeSavedHost(
  id: 'HOST-9Z8Y-7X6W-5V4U',
  label: 'Studio mini',
  lastConnected: 1700000900,
);

class _Started {
  final ids = <String>[];
  final fixture = RemoteFixture();

  Future<StartedBackend> start(HostLinks links, String id) async {
    ids.add(id);
    return fixture.start(links, id);
  }
}

Future<(HostController, FakeHostLinks, _Started)> _open(
  WidgetTester tester, {
  List<SavedHostEntry> hosts = const [],
  bool failOpen = false,
  HostSettings? settings,
  Size size = phone,
  FakeViewPadding? bars,
  FakeRemoteAccess? access,
  FakeFiles? files,
}) async {
  final links = FakeHostLinks(hosts: hosts);
  final started = _Started();
  final controller = Played(hostLinks: links).controller(
    localHost: false,
    phoneAccess: (_) => access ?? FakeRemoteAccess(),
    remoteStarter: failOpen
        ? (_, _) async => throw const HostLinkError(
            kind: HostLinkErrorKind.unreachable,
            message: 'unreachable',
          )
        : settings == null
        ? started.start
        : (links, id) async {
            started.ids.add(id);
            return started.fixture.start(links, id, settings: settings);
          },
  );
  addTearDown(controller.close);
  await pumpApp(
    tester,
    controller,
    size: size,
    density: Density.touch,
    bars: bars,
    services: phoneServices(files ?? FakeFiles()),
  );
  // The last host opens after start up; give it time.
  for (var i = 0; i < 4; i++) {
    await settle(tester);
  }
  return (controller, links, started);
}

Future<void> _tap(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey(key));
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await settle(tester);
}

/// The phone's browser: records what it was asked to open.
class _Browser extends UrlLauncherPlatform {
  final opened = <(String, PreferredLaunchMode)>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    opened.add((url, options.mode));
    return true;
  }
}

/// At least 44 dp each way where taps land. The kit's frameless buttons take
/// taps past the box they are drawn and read in, so a small box passes when a
/// tap 22 dp from its middle still reaches the same control. A text field's
/// frame takes its taps and is the kit's.
class _FingerTargets extends MinimumTapTargetGuideline {
  const _FingerTargets(this.tester)
    : super(size: const Size.square(44), link: 'test/phone_test.dart');

  final WidgetTester tester;

  @override
  bool shouldSkipNode(SemanticsNode node) =>
      super.shouldSkipNode(node) ||
      node.flagsCollection.isTextField ||
      _reaches(node);

  bool _reaches(SemanticsNode node) {
    var box = node.rect;
    for (SemanticsNode? n = node; n != null; n = n.parent) {
      if (n.transform case final transform?) {
        box = MatrixUtils.transformRect(transform, box);
      }
    }
    final middle = box.center;
    final control = _control(middle);
    const reach = 21.9;
    return control != null &&
        [
          if (box.width < size.width) ...[
            const Offset(-reach, 0),
            const Offset(reach, 0),
          ],
          if (box.height < size.height) ...[
            const Offset(0, -reach),
            const Offset(0, reach),
          ],
        ].every((d) => _control(middle + d) == control);
  }

  /// What takes a tap at [at].
  RenderPointerListener? _control(Offset at) => tester
      .hitTestOnBinding(at)
      .path
      .map((entry) => entry.target)
      .whereType<RenderPointerListener>()
      .firstOrNull;
}

void main() {
  tearDown(() => linkScanner = null);

  group('Phone, no host', () {
    testWidgets('says so and offers the host menu', (tester) async {
      await _open(tester);
      expect(find.byKey(const ValueKey('phone-home-message')), findsOneWidget);
      expect(find.text('No host yet'), findsOneWidget);
      // Nothing to start a chat in: the one button adds a host.
      expect(find.byKey(const ValueKey('phone-new-chat')), findsNothing);
      await _tap(tester, 'phone-home-action');
      expect(find.byKey(const ValueKey('add-host-link')), findsOneWidget);
    });

    testWidgets('the host menu offers Add a host', (tester) async {
      await _open(tester);
      await _tap(tester, 'phone-host-button');
      expect(find.byKey(const ValueKey('host-menu-add')), findsOneWidget);
      await _tap(tester, 'host-sheet-close');
      expect(find.byKey(const ValueKey('host-menu-add')), findsNothing);
    });

    testWidgets('has no local host, sharing or tray', (tester) async {
      final (controller, _, _) = await _open(tester);
      expect(controller.localHost, isFalse);
      expect(controller.phase, HostPhase.running);
      await _tap(tester, 'phone-host-button');
      expect(find.text('This computer'), findsNothing);
    });
  });

  group('Phone, the mascot', () {
    MotionArtView cat(WidgetTester tester) =>
        tester.widget<MotionArtView>(find.byType(MotionArtView));

    testWidgets('follows the theme until Settings picks a cat', (tester) async {
      final (controller, _, _) = await _open(tester);
      Future<void> pick(AppPrefs prefs, String name) async {
        await controller.updatePrefs(prefs);
        await settle(tester);
        expect(cat(tester).semanticLabel, name);
      }

      // The test app is always light, so dark is checked on the rule itself.
      expect(cat(tester).semanticLabel, 'Bubbles');
      expect(Mascot.of(MascotSetting.automatic, Brightness.dark), Mascot.baron);
      await pick(const AppPrefs(mascot: MascotSetting.baron), 'Baron');
      expect(
        AppPrefs.fromJson(controller.prefs.toJson()).mascot,
        MascotSetting.baron,
      );

      await _tap(tester, 'phone-settings');
      await _tap(tester, 'settings-nav-general');
      await _tap(tester, 'mascot-bubbles');
      expect(controller.prefs.mascot, MascotSetting.bubbles);
    });

    testWidgets('is petted while held and calms down after', (tester) async {
      await _open(tester);
      // The names the app asks for exist in both cats' files: a wrong one
      // throws here.
      await tester.tap(find.byType(MotionArtView));
      await tester.pump();
      final hand = await tester.startGesture(
        tester.getCenter(find.byType(MotionArtView)),
      );
      await tester.pump(kLongPressTimeout);
      await tester.pump();
      expect(cat(tester).state, 'petted');
      await hand.up();
      await tester.pump(const Duration(milliseconds: 500));
      expect(cat(tester).state, 'petted');
      await tester.pump(const Duration(milliseconds: 500));
      expect(cat(tester).state, 'rest');
    });

    testWidgets('has a tail and ears that wobble instead', (tester) async {
      await _open(tester);
      final box = tester.getRect(find.byType(MotionArtView));
      for (final spot in const [Offset(169, 140), Offset(56, 36)]) {
        final hand = await tester.startGesture(
          box.topLeft + spot * (box.height / 200),
        );
        await tester.pump(kLongPressTimeout);
        await tester.pump(const Duration(seconds: 1));
        expect(cat(tester).state, 'rest');
        await hand.up();
        await tester.pump();
      }
    });
  });

  group('Phone, saved hosts', () {
    testWidgets('opens the host connected to last', (tester) async {
      final (controller, _, started) = await _open(
        tester,
        hosts: [_maya, _studio],
      );
      expect(started.ids, [_studio.id]);
      expect(controller.openHostId, _studio.id);
      expect(find.byKey(const ValueKey('phone-home-message')), findsNothing);
    });

    testWidgets('the chat list is home and a tapped chat opens over it', (
      tester,
    ) async {
      await _open(tester, hosts: [_maya]);
      expect(find.byKey(const ValueKey('needs-row-c1')), findsOneWidget);
      await _tap(tester, 'needs-row-c1');
      expect(find.byKey(const ValueKey('needs-row-c1')), findsNothing);
    });

    testWidgets('the chat list searches the host, with no shortcut hint', (
      tester,
    ) async {
      final (_, _, started) = await _open(tester, hosts: [_maya]);
      expect(find.text('Search all projects'), findsOneWidget);
      expect(find.text('Ctrl K'), findsNothing);

      await tester.enterText(
        find.byKey(const ValueKey('chat-search-field')),
        'quota',
      );
      await tester.pump(const Duration(milliseconds: 300));
      await settle(tester);

      expect(started.fixture.searches.single['query'], 'quota');
      expect(find.byKey(const ValueKey('search-row-c1')), findsOneWidget);
      expect(find.byKey(const ValueKey('needs-row-c1')), findsNothing);
      // A found chat opens over the list.
      await _tap(tester, 'search-row-c1');
      expect(find.byKey(const ValueKey('search-row-c1')), findsNothing);
    });

    testWidgets('says why a host could not be opened', (tester) async {
      final (controller, _, _) = await _open(
        tester,
        hosts: [_maya],
        failOpen: true,
      );
      expect(controller.openError, isNotNull);
      expect(find.byKey(const ValueKey('phone-home-message')), findsOneWidget);
      // Saved hosts, none open: the button lists them, and the notice at the
      // bottom does not cover it.
      final button = tester.getRect(
        find.byKey(const ValueKey('phone-home-action')),
      );
      final notice = tester.getRect(
        find.byKey(const ValueKey('host-open-notice')),
      );
      expect(button.bottom, lessThanOrEqualTo(notice.top));
      await _tap(tester, 'phone-home-action');
      expect(find.byKey(const ValueKey('host-menu-add')), findsOneWidget);
    });

    testWidgets('a long open error wraps inside the screen', (tester) async {
      await _open(tester, hosts: [_maya], failOpen: true);
      final box = tester.getRect(
        find.byKey(const ValueKey('host-open-notice')),
      );
      expect(box.left, greaterThanOrEqualTo(0));
      expect(box.right, lessThanOrEqualTo(phone.width));
    });

    testWidgets('the host menu lists them', (tester) async {
      await _open(tester, hosts: [_maya], failOpen: true);
      await _tap(tester, 'phone-host-button');
      expect(
        find.byKey(ValueKey('host-menu-item-${_maya.id}')),
        findsOneWidget,
      );
    });
  });

  group('Phone services', () {
    test('a link opens in the phone browser', () async {
      final browser = _Browser();
      UrlLauncherPlatform.instance = browser;
      final open = phoneServices(FakeFiles()).open;
      await open(Uri.parse('https://example.test/sign-in?a=1'));
      expect(browser.opened, [
        (
          'https://example.test/sign-in?a=1',
          PreferredLaunchMode.externalApplication,
        ),
      ]);
      await expectLater(
        open(Uri.parse('intent://pair#Intent;end')),
        throwsStateError,
      );
      expect(browser.opened, hasLength(1));
    });

    for (final (outcome, answer) in [
      ('saved', const SavedFile()),
      ('cancelled', null),
    ]) {
      testWidgets('the key file goes to the save dialog: $outcome', (
        tester,
      ) async {
        final files = FakeFiles()..saveAs = answer;
        final access = FakeRemoteAccess();
        await _open(tester, access: access, files: files);
        await _tap(tester, 'phone-settings');
        await _tap(tester, 'settings-nav-remote');
        await _tap(tester, 'remote-manage-key');
        await _tap(tester, 'key-export');
        for (final field in ['export-pass1', 'export-pass2']) {
          await tester.enterText(find.byKey(ValueKey(field)), 'long enough');
        }
        await settle(tester);
        await _tap(tester, 'export-save');

        const name = 'bubblepaw-D3SK-7XQ2.bpkey';
        expect(files.calls, ['save $name']);
        // Cancelled: still in the form, with no error, ready to try again.
        final done = answer != null;
        if (done) expect(files.saved[name], access.exportedFile);
        expect(
          find.text('Saved the key file.'),
          done ? findsOneWidget : findsNothing,
        );
        expect(find.byKey(const ValueKey('export-error')), findsNothing);
        if (!done) {
          await _tap(tester, 'export-save');
          expect(files.calls, hasLength(2));
        }
      });
    }
  });

  group('Phone settings', () {
    testWidgets('lists the sections the phone has', (tester) async {
      await _open(tester);
      await _tap(tester, 'phone-settings');
      for (final s in [
        'general',
        'models',
        'tools',
        'mcp',
        'skills',
        'remote',
        'about',
      ]) {
        expect(find.byKey(ValueKey('settings-nav-$s')), findsOneWidget);
      }
      expect(find.byKey(const ValueKey('settings-nav-feedback')), findsNothing);
    });

    testWidgets('General is the theme and the turn layout', (tester) async {
      final (controller, _, _) = await _open(tester);
      await _tap(tester, 'phone-settings');
      await _tap(tester, 'settings-nav-general');
      expect(find.text('Theme'), findsOneWidget);
      expect(find.text('Turn layout'), findsOneWidget);
      // No grey helper line under the settings.
      expect(
        find.text('How the steps of a finished turn are shown.'),
        findsNothing,
      );
      expect(find.text('Collapsed'), findsOneWidget);
      expect(controller.prefs.turnLayout, TurnLayoutSetting.collapsed);
      await _tap(tester, 'turn-layout-open');
      expect(controller.prefs.turnLayout, TurnLayoutSetting.open);
      expect(find.text('Open at login'), findsNothing);
      expect(find.text('Storage'), findsNothing);
    });

    testWidgets('About shows the versions and licences only', (tester) async {
      await _open(tester);
      await _tap(tester, 'phone-settings');
      await _tap(tester, 'settings-nav-about');
      expect(find.text('Versions'), findsOneWidget);
      expect(find.text('UI kit'), findsOneWidget);
      expect(find.byKey(const ValueKey('about-licences')), findsOneWidget);
      expect(find.byKey(const ValueKey('update-check')), findsNothing);
      expect(find.text('Core'), findsNothing);
      expect(find.byKey(const ValueKey('about-feedback')), findsNothing);
    });

    testWidgets('the list rows say what the host has', (tester) async {
      final settings = FakeHostSettings(
        values: {...sampleToolsValues(), 'model.main': 'demo/scripted'},
        toolList: sampleTools,
        skillList: sampleSkills,
        mcpList: sampleMcpServers,
      );
      await _open(tester, hosts: [_maya], settings: settings);
      await _tap(tester, 'rail-settings');
      expect(find.text('Default demo/scripted'), findsOneWidget);
      expect(find.textContaining('Main chat uses '), findsOneWidget);
      expect(
        find.textContaining('${sampleMcpServers.length} servers, '),
        findsOneWidget,
      );
      expect(find.textContaining(RegExp(r'^\d+ of \d+ on$')), findsOneWidget);
    });

    testWidgets('a failed read leaves the row without a summary', (
      tester,
    ) async {
      await _open(tester, hosts: [_maya], settings: _Unreadable());
      await _tap(tester, 'rail-settings');
      expect(find.byKey(const ValueKey('settings-nav-models')), findsOneWidget);
      expect(find.textContaining('Default '), findsNothing);
      expect(find.textContaining('Main chat uses'), findsNothing);
      expect(find.textContaining(' running'), findsNothing);
      expect(find.textContaining(RegExp(r'^\d+ of \d+ on$')), findsNothing);
      expect(find.textContaining('rror'), findsNothing);
    });

    testWidgets('Main chat uses is a full-width select', (tester) async {
      await _open(tester, hosts: [_maya], settings: sampleToolSettings());
      await _tap(tester, 'rail-settings');
      await _tap(tester, 'settings-nav-tools');
      final field = tester.getRect(
        find.byKey(const ValueKey('main-toolset-field')),
      );
      expect(field.width, greaterThan(375 - 48));
      await _tap(tester, 'main-toolset-field');
      expect(find.byKey(const ValueKey('option-all')), findsOneWidget);
    });

    testWidgets('Remote access is the device and its hosts', (tester) async {
      await _open(tester, hosts: [_maya], failOpen: true);
      await _tap(tester, 'phone-settings');
      await _tap(tester, 'settings-nav-remote');
      expect(find.byKey(const ValueKey('remote-manage-key')), findsOneWidget);
      expect(find.byKey(const ValueKey('remote-device-id')), findsOneWidget);
      expect(find.byKey(const ValueKey('hosts-add')), findsOneWidget);
      expect(find.text('Share this host'), findsNothing);
      expect(find.text('Pair a device'), findsNothing);
    });
  });

  group('Phone, system bars', () {
    testWidgets('screens stay clear of the status and gesture bars', (
      tester,
    ) async {
      const size = Size(412, 915);
      await _open(
        tester,
        hosts: [_maya],
        size: size,
        bars: const FakeViewPadding(top: 48, bottom: 24),
      );
      final top = find.byKey(const ValueKey('remote-new-chat'));
      expect(tester.getTopLeft(top).dy, greaterThanOrEqualTo(48));
      final settings = find.byKey(const ValueKey('rail-settings'));
      expect(tester.getBottomLeft(settings).dy, lessThanOrEqualTo(915 - 24));
      await _tap(tester, 'rail-settings');
      final back = find.byKey(const ValueKey('settings-back'));
      expect(tester.getTopLeft(back).dy, greaterThanOrEqualTo(48));
    });
  });

  group('Phone, keyboard', () {
    // A short screen with the keyboard up leaves the chat little room. The
    // composer must stay above the keyboard and below the status bar, with the
    // question card scrolling in what is left (the app no longer holds the
    // keyboard back to keep 480 dp for the chat).
    testWidgets('the composer stays in view on a 640 dp screen', (
      tester,
    ) async {
      const size = Size(412, 640);
      const keyboard = 300.0;
      final controller = Played(hostLinks: FakeHostLinks(hosts: [_maya]))
          .controller(
            localHost: false,
            phoneAccess: (_) => FakeRemoteAccess(),
            remoteStarter: (links, id) async {
              final fixture = RemoteFixture();
              final backend = await playedScript(
                scripts: [mixedQuestionScript()],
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
        size: size,
        density: Density.touch,
        bars: const FakeViewPadding(top: 48, bottom: 24),
      );
      for (var i = 0; i < 4; i++) {
        await settle(tester);
      }
      final row = find.byWidgetPredicate((w) {
        final key = w.key;
        return key is ValueKey<String> &&
            (key.value.startsWith('needs-row-') ||
                key.value.startsWith('rail-row-'));
      });
      await tester.tap(row.first);
      await settle(tester);
      tester.view.viewInsets = const FakeViewPadding(bottom: keyboard);
      addTearDown(tester.view.resetViewInsets);
      await settle(tester);
      final box = tester.getRect(find.byType(EditableText).last);
      expect(box.height, greaterThan(0));
      expect(box.top, greaterThanOrEqualTo(48));
      expect(box.bottom, lessThanOrEqualTo(size.height - keyboard));
    });
  });

  group('Phone, tap targets', () {
    // Every control a finger can press on the app's own screens is at least
    // 44 dp each way. The chat is the kit's and has its own checks.
    final screens = <String, Future<void> Function(WidgetTester tester)>{
      'no host yet': (tester) async {
        await _open(tester);
      },
      'the add-host screen': (tester) async {
        await _open(tester);
        await _tap(tester, 'phone-settings');
        await _tap(tester, 'settings-nav-remote');
        await _tap(tester, 'hosts-add');
      },
      'the settings list': (tester) async {
        await _open(tester, hosts: [_maya]);
        await _tap(tester, 'rail-settings');
      },
      'the remote access settings': (tester) async {
        await _open(tester);
        await _tap(tester, 'phone-settings');
        await _tap(tester, 'settings-nav-remote');
      },
    };
    for (final screen in screens.entries) {
      testWidgets('on ${screen.key}', (tester) async {
        final semantics = tester.ensureSemantics();
        await screen.value(tester);
        await expectLater(tester, meetsGuideline(_FingerTargets(tester)));
        semantics.dispose();
      });
    }
  });

  group('Phone, add a host', () {
    Future<void> openAdd(WidgetTester tester) async {
      await _tap(tester, 'phone-settings');
      await _tap(tester, 'settings-nav-remote');
      await _tap(tester, 'hosts-add');
    }

    testWidgets('pastes the link, compares the number, adds the host', (
      tester,
    ) async {
      final (_, links, _) = await _open(tester);
      await openAdd(tester);
      expect(find.byKey(const ValueKey('add-host-scan')), findsNothing);
      await tester.enterText(
        find.byKey(const ValueKey('add-host-link')),
        _link,
      );
      await settle(tester);
      await _tap(tester, 'add-host-connect');
      expect(find.text('482 913'), findsOneWidget);
      links.pairings.single.confirm();
      await settle(tester);
      expect(find.byKey(const ValueKey('add-host-added')), findsOneWidget);
    });

    testWidgets('scans the QR code when the camera is there', (tester) async {
      linkScanner = (_) async => _link;
      final (_, links, _) = await _open(tester);
      await openAdd(tester);
      await _tap(tester, 'add-host-scan');
      expect(links.pairings, hasLength(1));
      expect(find.text('482 913'), findsOneWidget);
    });

    testWidgets('backing out of the scan adds nothing', (tester) async {
      linkScanner = (_) async => null;
      final (_, links, _) = await _open(tester);
      await openAdd(tester);
      await _tap(tester, 'add-host-scan');
      expect(links.pairings, isEmpty);
      expect(find.byKey(const ValueKey('add-host-link')), findsOneWidget);
    });
  });
}

/// A host whose settings cannot be read.
class _Unreadable extends FakeHostSettings {
  @override
  Future<List<HostSetting>> get([String? key]) async =>
      throw const HostSettingsException('no');

  @override
  Future<HostSkills> skills() async => throw const HostSettingsException('no');

  @override
  Future<List<McpServerStatus>> mcpServers() async =>
      throw const HostSettingsException('no');
}
