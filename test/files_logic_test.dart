// The logic behind the Files tab: host paths, the host's files calls, the
// controller's state and its drafts.

import 'dart:async';
import 'dart:io';

import 'package:bubblepaw_desktop/src/files/files_controller.dart';
import 'package:bubblepaw_desktop/src/files/host_files.dart';
import 'package:bubblepaw_desktop/src/files/host_path.dart';
import 'package:bubblepaw_desktop/src/platform/drafts_store.dart';
import 'package:bubblepaw_desktop/src/remote/remote_chats.dart';
import 'package:flutter_test/flutter_test.dart';

import 'files_fakes.dart';

Map<String, Object?> folderListing(
  String path, {
  String? parent,
  List<String> names = const [],
  bool truncated = false,
}) => {
  'path': path,
  'parent': ?parent,
  'entries': [
    for (final name in names) {'name': name, 'kind': 'file'},
  ],
  'truncated': truncated,
};

void main() {
  test('host paths work as text on Windows, Unix and UNC', () {
    final cases = <(String, String, List<HostPathPart>)>[
      (
        r'C:\a\b',
        'b',
        [
          (label: 'This PC', path: '/'),
          (label: r'C:\', path: r'C:\'),
          (label: 'a', path: r'C:\a'),
          (label: 'b', path: r'C:\a\b'),
        ],
      ),
      (
        '/a/b',
        'b',
        [
          (label: '/', path: '/'),
          (label: 'a', path: '/a'),
          (label: 'b', path: '/a/b'),
        ],
      ),
      (
        r'\\server\share\x',
        'x',
        [
          (label: r'\\server\share', path: r'\\server\share'),
          (label: 'x', path: r'\\server\share\x'),
        ],
      ),
    ];
    for (final (path, name, expected) in cases) {
      expect(parts(path), expected, reason: path);
      expect(nameOf(path), name, reason: path);
    }
    expect(nameOf('/'), '/');
    expect(nameOf(r'C:\'), r'C:\');

    expect(join(r'C:\Users\maya', 'notes.txt'), r'C:\Users\maya\notes.txt');
    expect(join(r'C:\', 'notes.txt'), r'C:\notes.txt');
    expect(join('/', r'C:\'), r'C:\');
    expect(join('/', 'notes.txt'), '/notes.txt');
    expect(join('/home/maya/', 'notes.txt'), '/home/maya/notes.txt');
    expect(join('/home/maya', '/etc'), '/etc');
    expect(join('/home/maya', 'a:b'), '/home/maya/a:b');
    expect(join('/home/maya', r'\x'), r'/home/maya/\x');
    expect(join('/home/maya', r'C:\'), r'/home/maya/C:\');
    expect(join(r'C:\Users\maya', r'\notes.txt'), r'C:\Users\maya\notes.txt');
    expect(
      join(r'C:\Users\maya', 'sub/notes.txt'),
      r'C:\Users\maya\sub/notes.txt',
    );
    expect(isAbsolute('/a'), isTrue);
    expect(isAbsolute(r'C:\a'), isTrue);
    expect(isAbsolute('a/b'), isFalse);
  });

  test('a late folder answer never replaces a newer one', () async {
    final pending = <String, Completer<Object?>>{};
    final files = HostFiles((method, params) {
      expect(method, 'files.list');
      final path = params['path']! as String;
      return (pending[path] = Completer<Object?>()).future;
    });
    final controller = FilesController(files, drafts: Drafts());
    addTearDown(controller.dispose);

    final first = controller.openFolder('/first');
    pending['/first']!.complete(folderListing('/first', names: ['a.txt']));
    await first;
    expect(controller.entries.single.name, 'a.txt');

    final second = controller.openFolder('/second');
    expect(controller.folderLoading, isTrue);
    expect(controller.folderPath, '/first');
    expect(controller.entries.single.name, 'a.txt');

    final third = controller.openFolder('/third');
    pending['/third']!.complete(folderListing('/third', names: ['c.txt']));
    await third;
    pending['/second']!.complete(folderListing('/second', names: ['b.txt']));
    await second;

    expect(controller.folderPath, '/third');
    expect(controller.entries.single.name, 'c.txt');
    expect(controller.folderLoading, isFalse);
    expect(controller.folderError, isNull);
  });

  test('a draft survives closing the tab', () async {
    final drafts = Drafts();
    final files = HostFiles((method, params) async {
      expect(method, 'files.read');
      return {
        'path': params['path'],
        'text': 'on disk',
        'size': 7,
        'version': 'v1',
      };
    });
    final first = FilesController(files, drafts: drafts);
    await first.openFile('/note.txt');
    first.edit('unsaved words');
    expect(first.dirty, isTrue);
    first.dispose();

    final second = FilesController(files, drafts: drafts);
    addTearDown(second.dispose);
    await second.openFile('/note.txt');
    expect(second.text, 'unsaved words');
    expect(second.savedText, 'on disk');
    expect(second.dirty, isTrue);
    expect(drafts['/note.txt']?.version, 'v1');
  });

  test('Windows line endings and a BOM survive a round trip', () async {
    final saved = <String>[];
    var onDisk = '\uFEFFone\r\ntwo\r\n';
    final files = HostFiles((method, params) async {
      switch (method) {
        case 'files.read':
          return {
            'path': '/note.txt',
            'text': onDisk,
            'size': onDisk.length,
            'version': 'v1',
          };
        case 'files.save':
          saved.add(params['text']! as String);
          onDisk = params['text']! as String;
          return {'version': 'v${saved.length + 1}'};
      }
      throw StateError(method);
    });
    final controller = FilesController(files, drafts: Drafts());
    addTearDown(controller.dispose);
    await controller.openFile('/note.txt');
    expect(controller.savedText, 'one\ntwo\n');
    controller.edit('one\ntwo\nthree\n');
    await controller.save();
    expect(saved.single, '\uFEFFone\r\ntwo\r\nthree\r\n');
    expect(controller.savedText, 'one\ntwo\nthree\n');

    // Mixed endings stay as they are and are saved back untouched.
    onDisk = 'a\r\nb\nc';
    await controller.openFile('/note.txt');
    expect(controller.savedText, 'a\r\nb\nc');
    controller.edit('a\r\nb\nchanged');
    await controller.save();
    expect(saved.last, 'a\r\nb\nchanged');
  });

  test('text typed while saving stays as a newer draft', () async {
    final save = Completer<Object?>();
    Map<String, Object?>? sent;
    final files = HostFiles((method, params) async {
      switch (method) {
        case 'files.read':
          return {
            'path': '/note.txt',
            'text': 'one',
            'size': 3,
            'version': 'v1',
          };
        case 'files.save':
          sent = params;
          return save.future;
      }
      throw StateError(method);
    });
    final drafts = Drafts();
    final controller = FilesController(files, drafts: drafts);
    addTearDown(controller.dispose);
    await controller.openFile('/note.txt');
    controller.edit('two');
    final writing = controller.save();
    expect(controller.saving, isTrue);
    controller.edit('three');
    save.complete({'version': 'v2'});
    await writing;

    expect(sent?['version'], 'v1');
    expect(sent?['text'], 'two');
    expect(controller.saving, isFalse);
    expect(controller.text, 'three');
    expect(controller.savedText, 'two');
    expect(controller.version, 'v2');
    expect(controller.dirty, isTrue);
    expect(drafts['/note.txt']?.text, 'three');
    expect(drafts['/note.txt']?.version, 'v2');
  });

  test('changed keeps the text; overwrite saves without a version', () async {
    final calls = <Map<String, Object?>>[];
    var refuse = true;
    final files = HostFiles((method, params) async {
      if (method == 'files.read') {
        return {'path': '/note.txt', 'text': 'old', 'size': 3, 'version': 'v1'};
      }
      if (method == 'files.save') {
        calls.add(Map.of(params));
        if (refuse) throw const RpcRefusal(-32024, 'file changed');
        return {'version': 'v2'};
      }
      throw StateError(method);
    });
    final drafts = Drafts();
    final controller = FilesController(files, drafts: drafts);
    addTearDown(controller.dispose);
    await controller.openFile('/note.txt');
    controller.edit('mine');
    await controller.save();

    expect(controller.conflict, isTrue);
    expect(controller.text, 'mine');
    expect(controller.savedText, 'old');
    expect(controller.dirty, isTrue);
    expect(controller.fileError?.kind, FilesErrorKind.changed);
    expect(calls.single['version'], 'v1');

    refuse = false;
    await controller.overwrite();
    expect(calls.last.containsKey('version'), isFalse);
    expect(calls.last['text'], 'mine');
    expect(controller.conflict, isFalse);
    expect(controller.dirty, isFalse);
    expect(controller.text, 'mine');
    expect(controller.savedText, 'mine');
    expect(controller.version, 'v2');
    expect(controller.fileError, isNull);
  });

  test('calls carry the session; host errors keep their sentences', () async {
    final calls = <(String, Map<String, Object?>)>[];
    final files = HostFiles((method, params) async {
      calls.add((method, params));
      switch (method) {
        case 'files.list':
          return {
            'path': '/home/maya',
            'parent': '/home',
            'entries': [
              {'name': 'notes.txt', 'kind': 'file', 'size': 12},
              {'name': 'bin', 'kind': 'dir', 'hidden': true},
            ],
            'truncated': true,
          };
        case 'files.read':
          return {
            'path': '/home/maya/notes.txt',
            'text': 'hello',
            'size': 5,
            'version': 'v1',
          };
        case 'files.save':
          return {'version': 'v2'};
      }
      throw StateError(method);
    });
    final folder = await files.list(sessionId: 'chat-1');
    expect(calls.last.$1, 'files.list');
    expect(calls.last.$2, {'session_id': 'chat-1'});
    expect(folder.path, '/home/maya');
    expect(folder.parent, '/home');
    expect(folder.truncated, isTrue);
    expect(folder.entries.first.size, 12);
    expect(folder.entries.last.isDir, isTrue);
    expect(folder.entries.last.hidden, isTrue);

    final file = await files.read(
      sessionId: 'chat-1',
      path: '/home/maya/notes.txt',
    );
    expect(file.text, 'hello');
    expect(file.version, 'v1');
    final saved = await files.save(
      sessionId: 'chat-1',
      path: '/home/maya/notes.txt',
      text: 'hello',
      version: 'v1',
    );
    expect(saved, 'v2');
    expect(calls.last.$2, {
      'session_id': 'chat-1',
      'path': '/home/maya/notes.txt',
      'text': 'hello',
      'version': 'v1',
    });

    final codes = <int, FilesErrorKind>{
      -32020: FilesErrorKind.missing,
      -32021: FilesErrorKind.isFolder,
      -32022: FilesErrorKind.tooLarge,
      -32023: FilesErrorKind.notText,
      -32024: FilesErrorKind.changed,
      -32025: FilesErrorKind.noPermission,
      -32601: FilesErrorKind.oldHost,
    };
    for (final entry in codes.entries) {
      final failing = HostFiles((method, params) async {
        throw RpcRefusal(entry.key, 'host');
      });
      try {
        await failing.list();
        fail('expected FilesError for ${entry.key}');
      } on FilesError catch (error) {
        expect(error.kind, entry.value);
        expect(error.sentence, isNotEmpty);
      }
    }
    final other = HostFiles((method, params) async {
      throw const RpcRefusal(-32602, 'path must not be empty');
    });
    try {
      await other.list();
      fail('expected FilesError for other');
    } on FilesError catch (error) {
      expect(error.kind, FilesErrorKind.other);
      expect(error.sentence, 'path must not be empty');
    }
    expect(
      const FilesError(FilesErrorKind.missing).sentence,
      'This file is gone.',
    );
    expect(
      const FilesError(FilesErrorKind.oldHost).sentence,
      'Update BubblePaw on that computer.',
    );
  });

  test('a stored draft comes back and a changed host is a conflict', () async {
    final store = MemoryDraftsStore();
    var onDisk = 'on disk';
    var version = 'v1';
    final files = HostFiles((method, params) async {
      expect(method, 'files.read');
      return {
        'path': params['path'],
        'text': onDisk,
        'size': onDisk.length,
        'version': version,
      };
    });
    final firstDrafts = Drafts(store: store);
    final first = FilesController(files, drafts: firstDrafts);
    await first.openFile('/note.txt');
    first.edit('mine');
    await firstDrafts.flush();
    first.dispose();
    expect(store.drafts['/note.txt']?.text, 'mine');
    expect(store.drafts['/note.txt']?.version, 'v1');

    final rebuiltDrafts = Drafts(store: store);
    final second = FilesController(files, drafts: rebuiltDrafts);
    addTearDown(second.dispose);
    await second.openFile('/note.txt');
    expect(second.text, 'mine');
    expect(second.dirty, isTrue);
    expect(second.conflict, isFalse);

    onDisk = 'changed on the PC';
    version = 'v2';
    await second.openFile('/note.txt');
    expect(second.text, 'mine');
    expect(second.dirty, isTrue);
    expect(second.conflict, isTrue);
  });

  test('saving and discarding remove the stored draft', () async {
    final store = MemoryDraftsStore();
    final files = HostFiles((method, params) async {
      switch (method) {
        case 'files.read':
          return {
            'path': '/note.txt',
            'text': 'on disk',
            'size': 7,
            'version': 'v1',
          };
        case 'files.save':
          return {'version': 'v2'};
      }
      throw StateError(method);
    });
    final drafts = Drafts(store: store);
    final controller = FilesController(files, drafts: drafts);
    addTearDown(controller.dispose);
    await controller.openFile('/note.txt');
    controller.edit('mine');
    await controller.save();
    await drafts.flush();
    expect(store.drafts, isEmpty);

    controller.edit('again');
    await controller.discard();
    await drafts.flush();
    expect(store.drafts, isEmpty);
  });

  test('an unreadable drafts file is kept aside as .bad', () async {
    final dir = await Directory.systemTemp.createTemp('bp-drafts-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}${Platform.pathSeparator}drafts-local.json');
    await file.writeAsString('{not drafts');
    final store = FileDraftsStore(dir, 'local');
    expect(await store.load(), isEmpty);
    expect(await file.exists(), isFalse);
    final bad = File('${file.path}.bad');
    expect(await bad.exists(), isTrue);
    expect(await bad.readAsString(), '{not drafts');
  });
}
