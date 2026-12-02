// The controls on stage in the main views are distinct: no action sits on two
// controls and no two actions look alike (bb_ui_testing's control inventory).
// Runs against fake host settings, so the settings pages are as they are with
// a running host.

import 'package:bb_ui_testing/bb_ui_testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'scenes.dart';
import 'support.dart';
import 'tools_samples.dart';

const _allowlist = 'test/control-allowlist.txt';

void main() {
  testWidgets('the chat shell and the settings pages have no redundant '
      'controls', (tester) async {
    final settings = sampleToolSettings();
    await pumpApp(tester, Played(settings: settings).controller());
    expectDistinctControls(
      takeControlInventory(tester, view: 'chat'),
      allowlist: _allowlist,
      reportDirectory: null,
    );

    final show = find.byKey(const ValueKey('rail-show'));
    if (show.evaluate().isNotEmpty) {
      await tester.tap(show);
      await settle(tester);
    }
    await tester.tap(find.byKey(const ValueKey('rail-settings')));
    await settle(tester);
    for (final section in ['general', 'tools', 'skills', 'mcp', 'about']) {
      await tester.tap(find.byKey(ValueKey('settings-nav-$section')));
      await settle(tester);
      expectDistinctControls(
        takeControlInventory(tester, view: 'settings-$section'),
        allowlist: _allowlist,
        reportDirectory: null,
      );
    }
  });
}
