// An in-memory host for the Files tests: the files.list, files.read and
// files.save calls over a map of folders and text files.

import 'package:bubblepaw_desktop/src/files/drafts_store.dart';
import 'package:bubblepaw_desktop/src/files/host_files.dart';
import 'package:bubblepaw_desktop/src/remote/remote_chats.dart';

/// A drafts store kept in memory, for tests.
class MemoryDraftsStore implements DraftsStore {
  Map<String, Draft> drafts = {};
  int writes = 0;
  int removals = 0;

  @override
  Future<Map<String, Draft>> load() async => Map<String, Draft>.of(drafts);

  @override
  Future<void> save(Map<String, Draft> value) async {
    writes++;
    drafts = Map<String, Draft>.of(value);
  }

  @override
  Future<void> remove() async {
    removals++;
    drafts.clear();
  }
}

class FakeHostFiles {
  FakeHostFiles({this.home = '/home/maya/project'}) {
    _folders['/'] = true;
    _addParents(home);
  }

  final String home;
  final Map<String, bool> _folders = {};
  final Map<String, String> files = {};
  final Map<String, int> _versions = {};
  final Map<String, String> _sessionFolders = {};
  final Map<String, bool> hidden = {};
  int calls = 0;

  late final HostFiles host = HostFiles(call);

  void sessionFolder(String sessionId, String path) {
    _sessionFolders[sessionId] = path;
    _addParents(path);
  }

  void addFolder(String path) {
    _addParents(path);
  }

  void addFile(String path, String text, {bool hiddenFile = false}) {
    final slash = path.lastIndexOf('/');
    if (slash > 0) _addParents(path.substring(0, slash));
    _folders[_folderOf(path)] = true;
    files[path] = text;
    _versions.putIfAbsent(path, () => 1);
    if (hiddenFile) hidden[path] = true;
  }

  /// Changes the text on disk without going through the page, as another
  /// program would.
  void setDisk(String path, String text) {
    addFile(path, text);
    _versions[path] = (_versions[path] ?? 0) + 1;
  }

  void _addParents(String path) {
    if (path.isEmpty) return;
    _folders['/'] = true;
    final parts = path.split('/').where((p) => p.isNotEmpty).toList();
    var current = '';
    for (final part in parts) {
      current = '$current/$part';
      _folders[current] = true;
    }
  }

  static String _folderOf(String path) {
    final slash = path.lastIndexOf('/');
    return slash <= 0 ? '/' : path.substring(0, slash);
  }

  static String? _parentOf(String path) {
    if (path == '/' || path.isEmpty) return null;
    final parent = _folderOf(path);
    return parent == path ? null : parent;
  }

  Future<Object?> call(String method, Map<String, Object?> params) async {
    calls++;
    switch (method) {
      case 'files.list':
        final session = params['session_id'];
        final requested =
            params['path'] as String? ??
            (session is String ? _sessionFolders[session] : null) ??
            home;
        if (!_folders.containsKey(requested)) {
          throw const RpcRefusal(-32020, 'no such folder');
        }
        final prefix = requested == '/' ? '/' : '$requested/';
        final entries = <Map<String, Object?>>[];
        for (final folder in _folders.keys) {
          if (folder == requested || !folder.startsWith(prefix)) continue;
          final rest = folder.substring(prefix.length);
          if (rest.isEmpty || rest.contains('/')) continue;
          entries.add({'name': rest, 'kind': 'dir'});
        }
        for (final file in files.keys) {
          if (!file.startsWith(prefix)) continue;
          final rest = file.substring(prefix.length);
          if (rest.isEmpty || rest.contains('/')) continue;
          entries.add({
            'name': rest,
            'kind': 'file',
            'size': files[file]!.length,
            if (hidden[file] == true) 'hidden': true,
          });
        }
        entries.sort((a, b) {
          final af = a['kind'] == 'dir' ? 0 : 1;
          final bf = b['kind'] == 'dir' ? 0 : 1;
          if (af != bf) return af - bf;
          return (a['name']! as String).compareTo(b['name']! as String);
        });
        return {
          'path': requested,
          'parent': _parentOf(requested),
          'entries': entries,
          'truncated': false,
        };
      case 'files.read':
        final path = params['path']! as String;
        if (_folders.containsKey(path) && !files.containsKey(path)) {
          throw const RpcRefusal(-32021, 'is a folder');
        }
        final text = files[path];
        if (text == null) throw const RpcRefusal(-32020, 'no such file');
        return {
          'path': path,
          'text': text,
          'size': text.length,
          'version': 'v${_versions[path]}',
        };
      case 'files.save':
        final path = params['path']! as String;
        final text = params['text']! as String;
        final version = params['version'] as String?;
        if (!files.containsKey(path)) {
          throw const RpcRefusal(-32020, 'no such file');
        }
        final current = 'v${_versions[path]}';
        if (version != null && version != current) {
          throw const RpcRefusal(-32024, 'file changed');
        }
        files[path] = text;
        _versions[path] = (_versions[path] ?? 0) + 1;
        return {'version': 'v${_versions[path]}'};
      default:
        throw StateError('unexpected method $method');
    }
  }
}
