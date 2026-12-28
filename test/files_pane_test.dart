// The Files pane: browsing, editing, saving, conflicts and resizing, with a
// fake host.

import 'package:bb_ui/bb_ui.dart';
import 'package:bb_ui/chat.dart';
import 'package:bb_ui/code_editor.dart';
import 'package:bb_ui/files.dart';
import 'package:bb_ui_testing/bb_ui_testing.dart';
import 'package:bubblepaw_desktop/src/code_languages.dart';
import 'package:bubblepaw_desktop/src/files/files_controller.dart';
import 'package:bubblepaw_desktop/src/files/files_pane.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'files_fakes.dart';
import 'remote_chats_fakes.dart';
import 'support.dart';

Future<void> _pumpFiles(
  WidgetTester tester,
  FilesController controller, {
  Size size = const Size(1000, 700),
  Brightness brightness = Brightness.light,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(size: size),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: BbThemeScope(
          brightness: brightness,
          child: CodeLanguages(
            languages: appCodeLanguages,
            child: Builder(
              builder: (context) => ColoredBox(
                color: context.colors.bgPrimary,
                child: FilesPane(controller: controller),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('opens a folder, edits a file and saves with Ctrl+S', (
    tester,
  ) async {
    final host = FakeHostFiles()
      ..addFolder('/home/maya/project/lib')
      ..addFile('/home/maya/project/notes.txt', 'one\n')
      ..addFile('/home/maya/project/lib/main.dart', 'void main() {}\n');
    final controller = FilesController(host.host, drafts: Drafts());
    addTearDown(controller.dispose);
    await tester.runAsync(controller.start);
    await _pumpFiles(tester, controller, size: const Size(640, 700));

    expect(find.text('notes.txt'), findsOneWidget);
    expect(find.text('lib'), findsOneWidget);
    await tester.tap(find.text('lib'));
    await settle(tester);
    expect(controller.folderPath, '/home/maya/project/lib');
    expect(find.text('main.dart'), findsOneWidget);
    await tester.tap(find.text('project'));
    await settle(tester);
    expect(controller.folderPath, '/home/maya/project');
    expect(find.text('notes.txt'), findsOneWidget);
  });

  testWidgets('an open file edits and saves across the 720 breakpoint', (
    tester,
  ) async {
    final host = FakeHostFiles()
      ..addFolder('/home/maya/project/lib')
      ..addFile('/home/maya/project/notes.txt', 'one\n');
    final controller = FilesController(host.host, drafts: Drafts());
    addTearDown(controller.dispose);
    await tester.runAsync(controller.start);
    await _pumpFiles(tester, controller, size: const Size(640, 700));

    await tester.tap(find.text('notes.txt'));
    await settle(tester);
    expect(controller.filePath, '/home/maya/project/notes.txt');
    expect(find.byType(FileBrowser), findsNothing);
    expect(find.byType(CodeView), findsOneWidget);
    expect(find.text('notes.txt'), findsOneWidget);
    expect(find.text('Close'), findsOneWidget);
    expect(find.text('Done'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('files-edit')));
    await tester.pump();
    expect(find.byType(CodeEditor), findsOneWidget);
    final editor = tester.widget<CodeEditor>(find.byType(CodeEditor));
    editor.controller.edit(
      const CodeSelection.at(CodePosition(0, 0)),
      'changed\n',
    );
    await tester.pump();
    expect(controller.dirty, isTrue);
    expect(controller.text, 'changed\none\n');

    await expectSurvivesResize(
      tester,
      keeps: {'text': () => editor.controller.text},
    );
    expect(find.byType(CodeEditor), findsOneWidget);
    expect(editor.controller.text, 'changed\none\n');

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await settle(tester);

    expect(host.files['/home/maya/project/notes.txt'], 'changed\none\n');
    expect(controller.dirty, isFalse);

    tester.view.physicalSize = const Size(1000, 700);
    await tester.pump();
    expect(find.byType(FileBrowser), findsOneWidget);
    expect(find.byType(CodeEditor), findsOneWidget);
    expect(controller.text, 'changed\none\n');
  });

  testWidgets('a save conflict offers Overwrite', (tester) async {
    final host = FakeHostFiles()
      ..addFile('/home/maya/project/notes.txt', 'one\n');
    final controller = FilesController(host.host, drafts: Drafts());
    addTearDown(controller.dispose);
    await tester.runAsync(controller.start);
    await _pumpFiles(tester, controller, size: const Size(640, 700));

    await tester.tap(find.text('notes.txt'));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('files-edit')));
    await tester.pump();
    final editor = tester.widget<CodeEditor>(find.byType(CodeEditor));
    editor.controller.edit(
      const CodeSelection.at(CodePosition(0, 0)),
      'mine\n',
    );
    await tester.pump();
    host.setDisk('/home/maya/project/notes.txt', 'other\n');
    await tester.tap(find.byKey(const ValueKey('files-save')));
    await settle(tester);

    expect(controller.conflict, isTrue);
    expect(find.text('Changed on the PC'), findsOneWidget);
    expect(find.text('This file changed since you opened it.'), findsNothing);
    expect(find.byKey(const ValueKey('files-overwrite')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('files-overwrite')));
    await settle(tester);

    expect(host.files['/home/maya/project/notes.txt'], 'mine\none\n');
    expect(controller.conflict, isFalse);
    expect(find.text('Changed on the PC'), findsNothing);
  });

  testWidgets('an edit row opens its file in the Files pane on a saved host', (
    tester,
  ) async {
    final fixture = RemoteFixture();
    fixture.backend.items = [
      FileEdit(
        id: 'edit-1',
        diff: FileDiff(path: 'README.md'),
      ),
    ];
    final controller = fixture.controller();
    addTearDown(controller.close);
    await pumpApp(tester, controller);
    await tester.runAsync(() => controller.openRemoteHost(fixture.host.id));
    await settle(tester);

    await tester.tap(find.text('Open'));
    await settle(tester);

    expect(find.byType(AgentWorkspace), findsOneWidget);
    final view = tester.widget<CodeView>(find.byType(CodeView));
    expect(view.code, contains('Garden API'));
  });

  testWidgets('a rebuilt store restores the draft with its dot and conflict', (
    tester,
  ) async {
    final host = FakeHostFiles()
      ..addFile('/home/maya/project/notes.txt', 'one\n');
    late final MemoryDraftsStore store;
    late final FilesController first;
    await tester.runAsync(() async {
      store = MemoryDraftsStore();
      final firstDrafts = Drafts(store: store);
      first = FilesController(host.host, drafts: firstDrafts);
      await first.start();
      await first.openFile('/home/maya/project/notes.txt');
      first.edit('mine\n');
      await firstDrafts.flush();
    });
    first.dispose();

    late final FilesController second;
    await tester.runAsync(() async {
      final secondDrafts = Drafts(store: store);
      second = FilesController(host.host, drafts: secondDrafts);
      await second.start();
      await second.openFile('/home/maya/project/notes.txt');
    });
    addTearDown(second.dispose);
    await _pumpFiles(tester, second, size: const Size(640, 700));
    final semantics = tester.ensureSemantics();
    expect(second.text, 'mine\n');
    expect(second.dirty, isTrue);
    expect(second.conflict, isFalse);
    expect(find.byType(CodeView), findsOneWidget);
    expect(find.bySemanticsLabel('Unsaved changes'), findsOneWidget);
    semantics.dispose();

    host.setDisk('/home/maya/project/notes.txt', 'other\n');
    await tester.runAsync(
      () => second.openFile('/home/maya/project/notes.txt'),
    );
    await tester.pump();
    expect(second.text, 'mine\n');
    expect(second.dirty, isTrue);
    expect(second.conflict, isTrue);
    expect(find.text('Changed on the PC'), findsOneWidget);
    expect(find.byKey(const ValueKey('files-reload')), findsOneWidget);
    expect(find.byKey(const ValueKey('files-overwrite')), findsOneWidget);
  });

  testWidgets('opening a file with a line shows that line', (tester) async {
    final fixture = RemoteFixture();
    final lines = [for (var i = 1; i <= 15; i++) 'line $i'];
    fixture.hostFiles.addFile('$gardenApi/lib/a.dart', lines.join('\n'));
    fixture.backend.items = [
      FileEdit(
        id: 'edit-1',
        diff: FileDiff(path: 'README.md'),
      ),
    ];
    final controller = fixture.controller();
    addTearDown(controller.close);
    await pumpApp(tester, controller);
    await tester.runAsync(() => controller.openRemoteHost(fixture.host.id));
    await settle(tester);
    await tester.tap(find.text('Open'));
    await settle(tester);
    expect(find.byType(AgentWorkspace), findsOneWidget);
    expect(find.byType(CodeView), findsOneWidget);
    final pane = tester.widget<FilesPane>(find.byType(FilesPane));
    await tester.runAsync(
      () => pane.controller.openFile('$gardenApi/lib/a.dart', line: 12),
    );
    await settle(tester);
    var view = tester.widget<CodeView>(find.byType(CodeView));
    expect(view.code, contains('line 12'));
    expect(view.controller!.selection.start.line, 11);

    await tester.runAsync(
      () => pane.controller.openFile('$gardenApi/lib/a.dart', line: 999),
    );
    await settle(tester);
    view = tester.widget<CodeView>(find.byType(CodeView));
    expect(view.controller!.selection.start.line, 14);
  });
}
