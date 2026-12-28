// The state behind one Files tab: the folder on show, the open file, its
// draft and saving. A late answer from the host never replaces a newer one.

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'drafts_store.dart';
import 'host_files.dart';

export 'drafts_store.dart' show Draft;

/// The drafts of one host, held by the app across Files tabs and closes, and
/// written to [store] when one is given.
class Drafts {
  factory Drafts({
    DraftsStore? store,
    Duration saveDelay = const Duration(milliseconds: 500),
  }) => Drafts._(store, saveDelay);

  Drafts._(this._store, this._saveDelay) {
    if (_store == null) {
      _ready.complete();
    } else {
      unawaited(_load());
    }
  }

  final DraftsStore? _store;
  final Duration _saveDelay;
  final Map<String, Draft> _byPath = {};
  final Completer<void> _ready = Completer<void>();
  Timer? _timer;
  Future<void>? _writes;
  bool _dirty = false;
  bool _discarded = false;

  /// Done once the store's drafts are in memory.
  Future<void> get ready =>
      _ready.isCompleted ? Future<void>.value() : _ready.future;

  Future<void> _load() async {
    try {
      final loaded = await _store!.load();
      if (!_discarded) {
        for (final entry in loaded.entries) {
          _byPath.putIfAbsent(entry.key, () => entry.value);
        }
      }
    } on Object {
      // An unreadable store counts as empty.
    }
    if (!_ready.isCompleted) _ready.complete();
  }

  Draft? operator [](String path) => _byPath[path];

  void put(String path, Draft draft) {
    if (_discarded) return;
    _byPath[path] = draft;
    _changed();
  }

  void remove(String path) {
    if (_discarded) return;
    if (_byPath.remove(path) == null) return;
    _changed();
    if (_store != null) unawaited(flush());
  }

  bool contains(String path) => _byPath.containsKey(path);

  int get length => _byPath.length;

  void clear() {
    if (_discarded || _byPath.isEmpty) return;
    _byPath.clear();
    _changed();
  }

  void _changed() {
    if (_store == null || _discarded) return;
    _dirty = true;
    _timer?.cancel();
    _timer = Timer(_saveDelay, () {
      _timer = null;
      unawaited(_write());
    });
  }

  Future<void> _write() {
    final store = _store;
    if (store == null || _discarded || !_dirty) {
      return _writes ?? Future<void>.value();
    }
    _dirty = false;
    final snapshot = Map<String, Draft>.of(_byPath);
    final next = (_writes ?? Future<void>.value()).then((_) async {
      if (_discarded) return;
      try {
        await store.save(snapshot);
      } on Object {
        // Kept in memory for this session.
      }
    });
    _writes = next;
    unawaited(
      next.whenComplete(() {
        if (identical(_writes, next)) _writes = null;
      }),
    );
    return next;
  }

  /// Writes any pending change now.
  Future<void> flush() async {
    _timer?.cancel();
    _timer = null;
    if (_discarded) return;
    await _write();
    final pending = _writes;
    if (pending != null) await pending;
  }

  /// Stops writing and forgets the drafts, for a host removed from the app.
  Future<void> discard() async {
    _discarded = true;
    _timer?.cancel();
    _timer = null;
    _byPath.clear();
    _dirty = false;
    try {
      final pending = _writes;
      if (pending != null) await pending;
    } on Object {
      // Nothing to wait for.
    }
  }
}

/// The folder and open file of one Files tab.
class FilesController extends ChangeNotifier {
  FilesController(this._files, {required this.drafts});

  final HostFiles _files;

  /// Unsaved text by host path, shared across the host's tabs.
  final Drafts drafts;

  String? _sessionId;
  bool _started = false;
  String? _requestedFolder;
  int _folderTicket = 0;
  String? _folderPath;
  String? _folderParent;
  List<HostEntry> _entries = const [];
  bool _partial = false;
  bool _folderLoading = false;
  FilesError? _folderError;

  int _fileTicket = 0;
  String? _filePath;
  String? _savedText;
  String? _fileVersion;
  bool _fileLoading = false;
  bool _saving = false;
  bool _conflict = false;
  bool _bom = false;
  bool _crlf = false;
  FilesError? _fileError;
  int? _line;
  int _lineTicket = 0;
  bool _disposed = false;

  /// The folder on show; null before the first answer.
  String? get folderPath => _folderPath;

  /// The rows of the folder on show; the old rows stay while a new folder
  /// loads.
  List<HostEntry> get entries => _entries;

  /// The host cut the listing short.
  bool get partial => _partial;

  bool get folderLoading => _folderLoading;

  /// Why the last folder request failed; the old folder stays reachable.
  FilesError? get folderError => _folderError;

  /// Whether the host named a folder above the one on show.
  bool get canUp => _folderParent != null;

  /// The open file's path; null when no file is open.
  String? get filePath => _filePath;

  bool get hasFile => _filePath != null;

  /// The text on the host, as last read or saved.
  String? get savedText => _savedText;

  /// The host version of [savedText].
  String? get version => _fileVersion;

  bool get fileLoading => _fileLoading;
  bool get saving => _saving;

  /// Why the last file request or save failed.
  FilesError? get fileError => _fileError;

  /// The host refused a save because the file changed since the draft began.
  bool get conflict => _conflict;

  /// The line to show in the open file, one-based; null when none was asked.
  int? get lineTarget => _line;

  /// Changes whenever a line is asked for, even the same line again.
  int get lineTicket => _lineTicket;

  /// Marks [ticket] as shown, so a rebuilt pane does not jump there again.
  void lineShown(int ticket) {
    if (ticket == _lineTicket) _line = null;
  }

  /// The editor's text: the draft when there is one, else [savedText].
  String? get text {
    final path = _filePath;
    if (path == null) return null;
    return drafts[path]?.text ?? _savedText;
  }

  bool get hasDraft {
    final path = _filePath;
    return path != null && drafts.contains(path);
  }

  bool get dirty => hasDraft;

  /// Shows the folder [path], or the default for [sessionId] when [path] is
  /// null, and closes any open file (its draft stays).
  Future<void> start({String? sessionId, String? path}) async {
    _sessionId = sessionId;
    _clearFile();
    await _loadFolder(path);
  }

  /// Lists [path], keeping the old rows until the answer comes.
  Future<void> openFolder(String path) => _loadFolder(path);

  /// Goes to the current folder's parent, when the host named one.
  Future<void> up() async {
    final parent = _folderParent;
    if (parent == null) return;
    await _loadFolder(parent);
  }

  /// Asks for the current folder again, keeping any open file.
  Future<void> reloadFolder() async {
    if (_folderPath != null) {
      await _loadFolder(_folderPath);
    } else if (_started) {
      await _loadFolder(_requestedFolder);
    }
  }

  /// Reloads the open file from the host, keeping its draft, or the current
  /// folder when no file is open.
  Future<void> reload() async {
    final path = _filePath;
    if (path != null) {
      await openFile(path);
    } else if (_started) {
      await _loadFolder(_requestedFolder);
    }
  }

  /// Opens [path] for editing. An existing draft shows instead of the text on
  /// the host. With [line], the file opens on that line.
  Future<void> openFile(String path, {int? line}) async {
    final ticket = ++_fileTicket;
    _filePath = path;
    _savedText = null;
    _fileVersion = null;
    _fileLoading = true;
    _saving = false;
    _conflict = false;
    _bom = false;
    _crlf = false;
    _fileError = null;
    _line = null;
    _lineTicket++;
    _notify();
    try {
      await drafts.ready;
      if (_disposed || ticket != _fileTicket) return;
      final file = await _files.read(sessionId: _sessionId, path: path);
      if (_disposed || ticket != _fileTicket) return;
      var text = file.text;
      _bom = text.startsWith('\uFEFF');
      if (_bom) text = text.substring(1);
      _crlf = false;
      if (text.contains('\r\n')) {
        final rest = text.replaceAll('\r\n', '');
        if (!rest.contains('\n') && !rest.contains('\r')) {
          _crlf = true;
          text = text.replaceAll('\r\n', '\n');
        }
      }
      _savedText = text;
      _fileVersion = file.version;
      final draft = drafts[path];
      _conflict = draft != null && draft.version != file.version;
      if (line != null) {
        _line = line < 1 ? 1 : line;
        _lineTicket++;
      }
      _fileLoading = false;
      _fileError = null;
    } on Object catch (error) {
      if (_disposed || ticket != _fileTicket) return;
      final failure = _asFilesError(error);
      if (failure.kind == FilesErrorKind.isFolder) {
        _clearFile();
        _notify();
        await _loadFolder(path);
        return;
      }
      _fileLoading = false;
      _fileError = failure;
    }
    _notify();
  }

  /// Goes to [line] in the open file, showing it.
  void goToLine(int line) {
    if (_filePath == null) return;
    _line = line < 1 ? 1 : line;
    _lineTicket++;
    _notify();
  }

  /// Closes the open file; its unsaved text stays in [drafts].
  void closeFile() {
    if (_filePath == null && !_fileLoading) return;
    _clearFile();
    _notify();
  }

  /// Changes the open file's text, keeping it as a draft.
  void edit(String text) {
    final path = _filePath;
    final saved = _savedText;
    if (path == null || saved == null || _fileLoading) return;
    final existing = drafts[path];
    if (text == saved) {
      if (existing == null) return;
      drafts.remove(path);
      _conflict = false;
    } else {
      drafts.put(
        path,
        Draft(text: text, version: existing?.version ?? _fileVersion),
      );
    }
    _notify();
  }

  /// Saves the draft with the version it started from.
  Future<void> save() async {
    final path = _filePath;
    if (path == null || _fileLoading || _saving) return;
    final draft = drafts[path];
    if (draft == null) return;
    await _write(path, draft.text, version: draft.version);
  }

  /// Saves the draft without a version, overwriting what is on the host.
  Future<void> overwrite() async {
    final path = _filePath;
    if (path == null || _fileLoading || _saving) return;
    final draft = drafts[path];
    if (draft == null) return;
    await _write(path, draft.text);
  }

  /// Drops the draft and reads the file from the host anew.
  Future<void> discard() async {
    final path = _filePath;
    if (path == null) return;
    drafts.remove(path);
    _conflict = false;
    await openFile(path);
  }

  Future<void> _loadFolder(String? path) async {
    _started = true;
    _requestedFolder = path;
    final ticket = ++_folderTicket;
    _folderLoading = true;
    _folderError = null;
    _notify();
    try {
      final listing = await _files.list(sessionId: _sessionId, path: path);
      if (_disposed || ticket != _folderTicket) return;
      _folderPath = listing.path;
      _folderParent = listing.parent;
      _entries = listing.entries;
      _partial = listing.truncated;
      _folderLoading = false;
      _folderError = null;
    } on Object catch (error) {
      if (_disposed || ticket != _folderTicket) return;
      _folderLoading = false;
      _folderError = _asFilesError(error);
    }
    _notify();
  }

  Future<void> _write(String path, String text, {String? version}) async {
    final ticket = _fileTicket;
    _saving = true;
    _fileError = null;
    _notify();
    try {
      var wire = _crlf
          ? text.replaceAll('\r\n', '\n').replaceAll('\n', '\r\n')
          : text;
      if (_bom) wire = '\uFEFF$wire';
      final savedVersion = await _files.save(
        sessionId: _sessionId,
        path: path,
        text: wire,
        version: version,
      );
      final current = drafts[path];
      if (current != null) {
        if (current.text == text) {
          drafts.remove(path);
        } else {
          drafts.put(path, Draft(text: current.text, version: savedVersion));
        }
      }
      if (_disposed || ticket != _fileTicket || _filePath != path) return;
      _savedText = text;
      _fileVersion = savedVersion;
      _conflict = false;
      _fileError = null;
      _saving = false;
      _notify();
    } on Object catch (error) {
      if (_disposed || ticket != _fileTicket || _filePath != path) return;
      final failure = _asFilesError(error);
      _saving = false;
      _fileError = failure;
      if (failure.kind == FilesErrorKind.changed) _conflict = true;
      _notify();
    }
  }

  void _clearFile() {
    _fileTicket++;
    _filePath = null;
    _savedText = null;
    _fileVersion = null;
    _fileLoading = false;
    _saving = false;
    _conflict = false;
    _bom = false;
    _crlf = false;
    _fileError = null;
    _line = null;
    _lineTicket++;
  }

  static FilesError _asFilesError(Object error) =>
      error is FilesError ? error : const FilesError(FilesErrorKind.other);

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _folderTicket++;
    _fileTicket++;
    super.dispose();
  }
}
