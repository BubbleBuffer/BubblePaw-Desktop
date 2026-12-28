@Tags(['golden'])
library;

import 'package:bb_ui/bb_ui.dart';
import 'package:bb_ui/chat.dart';
import 'package:bb_ui/code.dart';
import 'package:bubblepaw_desktop/src/code_languages.dart';
import 'package:bubblepaw_desktop/src/files/files_controller.dart';
import 'package:bubblepaw_desktop/src/files/files_pane.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'files_fakes.dart';

FakeHostFiles _host() => FakeHostFiles()
  ..addFolder('/home/maya/project/lib')
  ..addFile(
    '/home/maya/project/README.md',
    '# Garden API\n\n'
    'Water the plants every morning. The notes live in '
    '[the guide](docs/guide.md).\n',
  )
  ..addFile(
    '/home/maya/project/lib/main.dart',
    'void main() {\n'
    "  print('hello');\n"
    '}\n',
  );

Future<void> _pump(
  WidgetTester tester,
  FilesController controller, {
  required Size size,
  required Brightness brightness,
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
  const narrow = Size(480, 900);
  const wide = Size(1000, 900);
  final cases = <(String, Size, String?)>[
    ('files_list_narrow', narrow, null),
    ('files_open_narrow', narrow, '/home/maya/project/README.md'),
    ('files_wide', wide, '/home/maya/project/lib/main.dart'),
  ];
  for (final (name, size, file) in cases) {
    for (final theme in {
      'light': Brightness.light,
      'dark': Brightness.dark,
    }.entries) {
      testWidgets('${name}_${theme.key}', (tester) async {
        final controller = FilesController(_host().host, drafts: Drafts());
        addTearDown(controller.dispose);
        await tester.runAsync(() async {
          await controller.start();
          if (file != null) await controller.openFile(file);
        });
        await _pump(
          tester,
          controller,
          size: size,
          brightness: theme.value,
        );
        await expectLater(
          find.byType(FilesPane),
          matchesGoldenFile('goldens/${name}_${theme.key}.png'),
        );
      });
    }
  }
}
