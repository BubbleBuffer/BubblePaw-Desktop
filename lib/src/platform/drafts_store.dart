// One JSON file per host in the app's data folder, beside the settings. A
// temporary file is written first and renamed into place.

import 'dart:io';

import '../files/drafts_store.dart';

class FileDraftsStore implements DraftsStore {
  FileDraftsStore(this.directory, this.hostKey);

  final Directory directory;
  final String hostKey;

  String get _name {
    final safe = hostKey.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    return 'drafts-$safe.json';
  }

  File get _file =>
      File('${directory.path}${Platform.pathSeparator}$_name');

  @override
  Future<Map<String, Draft>> load() async {
    try {
      if (!await _file.exists()) return {};
      final decoded = decodeDrafts(await _file.readAsString());
      if (decoded != null) return decoded;
      await _keepAside();
      return {};
    } on Object {
      await _keepAside();
      return {};
    }
  }

  Future<void> _keepAside() async {
    try {
      final bad = File('${_file.path}.bad');
      if (await bad.exists()) await bad.delete();
      await _file.rename(bad.path);
    } on Object {
      // Nothing else can be done with a file the system refuses.
    }
  }

  @override
  Future<void> save(Map<String, Draft> drafts) async {
    await directory.create(recursive: true);
    final temp = File('${_file.path}.tmp');
    await temp.writeAsString('${encodeDrafts(drafts)}\n', flush: true);
    try {
      await temp.rename(_file.path);
    } on Object {
      if (await _file.exists()) await _file.delete();
      await temp.rename(_file.path);
    }
  }

  @override
  Future<void> remove() async {
    try {
      if (await _file.exists()) await _file.delete();
    } on Object {
      // A file that cannot be removed is no worse than one left behind.
    }
  }
}
