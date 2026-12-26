// What a chat lets this device do: the links that open, and a saved host that
// paired it to read only.

import 'package:bb_ui/chat.dart';
import 'package:bb_ui/chat_fake.dart';
import 'package:bubblepaw_desktop/src/platform/releases.dart';
import 'package:bubblepaw_desktop/src/platform/safe_link.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'remote_chats_fakes.dart';
import 'scenes.dart';
import 'support.dart';

const _prose = 'Read the docs or a file.';
const _markdown =
    'Read [the docs](https://example.test/a?b=1&c=2) or '
    '[a file](file:///etc/passwd).';

ChatScript _linkScript() => ChatScript(
  chatId: 'links',
  title: 'Links',
  steps: const [
    ScriptStep(Duration.zero, {
      'kind': 'message.assistant',
      'itemId': 'a1',
      'markdown': _markdown,
    }),
  ],
);

Approval _approval(String id) => Approval(
  id: id,
  tool: 'exec',
  arguments: '{"command":"ls"}',
  requestedAt: remoteClock,
);

Future<void> _openHost(
  WidgetTester tester,
  RemoteFixture fixture, {
  PlatformServices services = const PlatformServices(),
}) async {
  final controller = fixture.controller();
  addTearDown(controller.close);
  await pumpApp(tester, controller, services: services);
  await tester.runAsync(() => controller.openRemoteHost(fixture.host.id));
  await settle(tester);
}

void main() {
  test('only web and mail addresses are safe to open', () {
    for (final (address, opens) in [
      ('https://example.test/a?b=1&c=2#d', 'https://example.test/a?b=1&c=2#d'),
      ('HTTP://example.test', 'http://example.test'),
      // Nothing in an address can end the argument it is passed in.
      ('https://example.test/" --x', 'https://example.test/%22%20--x'),
      ('mailto:maya@example.test', 'mailto:maya@example.test'),
      // A mail program may attach a file the address names.
      (
        'mailto:maya@example.test?attach=/etc/passwd',
        'mailto:maya@example.test',
      ),
      ('mailto:?attach=/etc/passwd', null),
      ('https:///no-host', null),
      ('file:///etc/passwd', null),
      ('file://server/share/run.exe', null),
      (r'\\server\share\run.exe', null),
      ('//server/share/run.exe', null),
      (r'C:\Windows\System32\calc.exe', null),
      ('javascript:alert(1)', null),
      ('data:text/html,hi', null),
      ('ms-settings:privacy', null),
      ('--version', null),
      ('docs/readme.md', null),
      ('', null),
    ]) {
      final url = Uri.tryParse(address);
      expect(
        url == null ? null : safeLink(url)?.toString(),
        opens,
        reason: address,
      );
    }
  });

  test('the desktop starts no program for an unsafe address', () async {
    await expectLater(
      openLink(Uri.parse('file:///nonexistent/run.exe')),
      throwsStateError,
    );
  });

  for (final saved in [false, true]) {
    testWidgets('a tapped link opens outside the app, '
        '${saved ? 'saved host' : 'this computer'}', (tester) async {
      final opened = <Uri>[];
      final services = PlatformServices(open: (url) async => opened.add(url));
      if (saved) {
        final fixture = RemoteFixture();
        fixture.backend.items = [
          AssistantMessage(id: 'a1', markdown: _markdown),
        ];
        await _openHost(tester, fixture, services: services);
      } else {
        final controller = Played(scripts: [_linkScript()]).controller();
        addTearDown(controller.close);
        await pumpApp(tester, controller, services: services);
      }
      expect(find.text(_prose, findRichText: true), findsOneWidget);
      await tester.tapOnText(find.textRange.ofSubstring('the docs'));
      await tester.tapOnText(find.textRange.ofSubstring('a file'));
      await settle(tester);
      expect(opened, [Uri.parse('https://example.test/a?b=1&c=2')]);
    });
  }

  for (final (profile, writes) in [('read', false), ('edit', true)]) {
    testWidgets('a device paired with $profile gets the controls it may use', (
      tester,
    ) async {
      final fixture = RemoteFixture(profile: profile);
      fixture.backend.approvals = [_approval('p1')];
      await _openHost(tester, fixture);
      fixture.backend.push(
        ApprovalRequested(seq: 16, chat: 'c1', approval: _approval('p2')),
      );
      await settle(tester);

      final controls = writes ? findsWidgets : findsNothing;
      expect(find.byType(AgentComposer), controls);
      expect(find.byType(ApprovalBar), controls);
      expect(find.byKey(const ValueKey('remote-new-chat')), controls);
      expect(find.byKey(const ValueKey('project-picker')), controls);
      expect(
        find.byKey(const ValueKey('project-new-chat-$gardenApi')),
        controls,
      );
      expect(
        find.text('This device can only read.'),
        writes ? findsNothing : findsOneWidget,
      );
      // The chat list still says who waits.
      expect(find.byKey(const ValueKey('needs-row-c1')), findsOneWidget);
    });
  }
}
