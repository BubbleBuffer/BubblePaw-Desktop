// The state behind one Files tab: the folder on show, the open file, its
// draft and saving. A late answer from the host never replaces a newer one.

import 'package:flutter/foundation.dart';

import 'host_files.dart';

/// Unsaved text for one path and the host version it started from.
class Draft {
  const Draft({required this.text, required this.version});

  final String text;
  final String? version;
}

/// The drafts of one host, held by the app across Files tabs and closes.
class Drafts {
  final Map<String, Draft> _byPath = {};

  Draft? operator [](String path) => _byPath[path];

  void put(String path, Draft draft) => _byPath[path] = draft;

  void remove(String path) => _byPath.remove(path);

  bool contains(String path) => _byPath.containsKey(path);

  int get length => _byPath.length;

  void clear() => _byPath.clear();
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
  /// the host.
  Future<void> openFile(String path) async {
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
    _notify();
    try {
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
      _fileLoading = false;
      _fileError = null;
    } on Object catch (error) {
      if (_disposed || ticket != _fileTicket) return;
      _fileLoading = false;
      _fileError = _asFilesError(error);
    }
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
