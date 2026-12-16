// The phone app against a real Core host, through a real relay, on an
// emulator (CI: tool/android_e2e.sh). The real app entry point runs with the
// real native library; the test only drives the UI and asserts what shows.
// The script prints the host's pairing payload as PAIR_LINK_B64, answers the
// host's [y/N] when this test reports the number, and takes a screenshot at
// each E2E-STEP line.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bubblepaw_desktop/main_phone.dart' as phone;
import 'package:bubblepaw_desktop/src/rust/api/hosts.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

const _linkB64 = String.fromEnvironment('PAIR_LINK_B64');
const _reply = 'Offline demo completed through native capabilities.';

// The root zone prints to logcat at once; the test zone's print is held back
// until the run ends, and the script reads the markers while it runs.
void _say(String line) => Zone.root.print(line);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('pairs, lists chats, chats with tool activity and approvals', (
    tester,
  ) async {
    expect(_linkB64, isNotEmpty, reason: 'PAIR_LINK_B64 is not set');
    final link = utf8.decode(base64Decode(_linkB64));

    Finder key(String k) => find.byKey(ValueKey(k));
    Finder keyed(String prefix) => find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey &&
          '${(w.key! as ValueKey).value}'.startsWith(prefix),
    );

    List<String> texts() => [
      for (final w in tester.widgetList<RichText>(find.byType(RichText)))
        w.text.toPlainText(),
    ];

    void dump(String why) {
      _say('E2E-TEXTS $why');
      for (final t in texts()) {
        if (t.trim().isNotEmpty) _say('E2E-TEXT ${t.replaceAll('\n', ' | ')}');
      }
    }

    Future<bool> until(
      bool Function() done, {
      int seconds = 30,
      Future<void> Function()? each,
    }) async {
      final end = DateTime.now().add(Duration(seconds: seconds));
      while (DateTime.now().isBefore(end)) {
        if (done()) return true;
        await tester.pump(const Duration(milliseconds: 250));
        if (each != null) await each();
      }
      return done();
    }

    Future<void> shown(String what, Finder f, {int seconds = 30}) async {
      if (!await until(() => f.evaluate().isNotEmpty, seconds: seconds)) {
        dump('missing: $what');
        fail('not shown within ${seconds}s: $what');
      }
    }

    Future<void> tap(String k) async {
      await shown(k, key(k));
      await tester.ensureVisible(key(k));
      await tester.tap(key(k));
      await tester.pump(const Duration(milliseconds: 400));
    }

    void step(String name) => _say('E2E-STEP $name');

    await phone.main();
    await tester.pump(const Duration(seconds: 1));
    step('start');
    await shown('home message', key('phone-home-message'));

    // The relay below is plain ws://. A real one is wss://, which needs trusted
    // roots on Android: a web server that is no relay must get as far as
    // answering the upgrade request with an HTTP status.
    Object? refused;
    try {
      await pairWithHost(
        dataDir: Directory.systemTemp.createTempSync('tls').path,
        link: jsonEncode({
          ...jsonDecode(link) as Map<String, dynamic>,
          'relay': 'wss://github.com',
        }),
        deviceName: 'tls check',
      );
    } on HostLinkError catch (error) {
      refused = error.message;
    }
    _say('E2E-TLS $refused');
    expect('$refused', contains('HTTP error'));

    // Show the steps of a finished turn open, so tool activity stays visible.
    await tap('phone-settings');
    await tap('settings-nav-general');
    await tap('turn-layout-open');
    await tap('settings-page-back');

    await tap('settings-nav-remote');
    await tap('hosts-add');
    await tester.enterText(key('add-host-link'), link);
    await tester.pump(const Duration(milliseconds: 400));
    step('link-entered');
    await tap('add-host-connect');
    await shown('number to compare', key('add-host-number'), seconds: 60);
    final number = (tester.widget<Text>(key('add-host-number')).data ?? '')
        .replaceAll(RegExp(r'\D'), '');
    expect(number, hasLength(6));
    _say('E2E-NUMBER $number');
    step('number');
    // The script confirms on the host once it has seen the same number.
    await shown('host added', key('add-host-added'), seconds: 90);
    step('paired');
    await tap('add-host-done');
    await tap('settings-page-back');
    await tap('settings-back');

    // Adding a host does not open it: the host menu does.
    await tap('phone-host-button');
    final hostItem = keyed('host-menu-item-');
    await shown('saved host in the menu', hostItem);
    await tester.tap(hostItem.first);
    await tester.pump(const Duration(milliseconds: 400));

    // The chat list is home: its search box and New chat show for the host.
    await shown('chat list', key('chat-search-field'), seconds: 60);
    await shown('new chat', find.text('New chat'));
    step('chat-list');

    await tester.tap(find.text('New chat').first);
    await tester.pump(const Duration(milliseconds: 400));
    final composer = find.bySemanticsLabel('Message to the agent');
    await shown('composer', composer);
    await tester.enterText(composer, 'List the files here');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Send').first);
    await tester.pump(const Duration(milliseconds: 400));
    step('sent');
    // The dock's error line must never show on a healthy chat: a decode
    // failure on the host's events once put a false "Something went wrong."
    // there while everything else worked.
    final banner = find.textContaining('Something went wrong');
    var bannerSeen = false;
    void checkBanner(String when) {
      if (banner.evaluate().isEmpty) return;
      bannerSeen = true;
      dump('error line $when');
    }

    checkBanner('after send');
    // The bubble can sit above the visible part of the lazy transcript, so the
    // send is proved by the host acting on it: its approvals and reply below.

    var approvals = 0;
    final approve = find.text('Approve');
    final replied = await until(
      () => find.textContaining(_reply).evaluate().isNotEmpty,
      seconds: 180,
      each: () async {
        checkBanner('while the run goes');
        if (approve.evaluate().isNotEmpty) {
          approvals++;
          step('approval-$approvals');
          await tester.tap(approve.first);
          await tester.pump(const Duration(milliseconds: 400));
        }
      },
    );
    step('reply');
    dump('after reply');
    checkBanner('after reply');
    expect(bannerSeen, isFalse, reason: 'the chat showed its error line');
    expect(replied, isTrue, reason: 'no streamed reply');
    _say('E2E-APPROVALS $approvals');

    // Tool activity: the demo run lists the workspace, writes, reads and
    // execs, and the open turn shows each call as a row. The list row can be
    // scrolled out of the lazy list at the phone's height, so it is not asserted.
    for (final tool in ['write', 'read', 'exec']) {
      expect(texts(), contains(tool), reason: 'no $tool activity row');
    }
    _say('E2E-ACTIVITY write read exec');
    // The host asked before the write and the exec.
    expect(approvals, 2, reason: 'approval prompts answered');

    // The chat is in the list now, under its project.
    await tap('rail-show');
    final project = find.text('workspace');
    await shown('project group', project);
    await tester.tap(project.first);
    await tester.pump(const Duration(milliseconds: 400));
    await shown('chat row', keyed('rail-row-'));
    step('chat-in-list');
  });
}
