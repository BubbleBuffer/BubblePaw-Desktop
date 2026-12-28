// The host's files calls (Core v0.20.0): browse, read and save files on the
// computer that runs the host, local or paired, without dart:io.

import '../remote/remote_chats.dart' show RawRequest, RpcRefusal;

/// Why a files call failed.
enum FilesErrorKind {
  missing,
  isFolder,
  tooLarge,
  notText,
  changed,
  noPermission,
  oldHost,
  other,
}

/// A failed files call, with one short sentence for people.
class FilesError implements Exception {
  const FilesError(this.kind, {this.hostMessage});

  final FilesErrorKind kind;

  /// The host's own words, kept for [FilesErrorKind.other].
  final String? hostMessage;

  /// One short sentence for people.
  String get sentence => switch (kind) {
    FilesErrorKind.missing => 'This file is gone.',
    FilesErrorKind.isFolder => 'This is a folder, not a file.',
    FilesErrorKind.tooLarge => 'This file is too big to open here.',
    FilesErrorKind.notText => 'This file is not text.',
    FilesErrorKind.changed => 'This file changed since you opened it.',
    FilesErrorKind.noPermission => 'BubblePaw cannot open this file.',
    FilesErrorKind.oldHost => 'Update BubblePaw on that computer.',
    FilesErrorKind.other => _other,
  };

  String get _other {
    final message = hostMessage;
    return message != null && message.isNotEmpty
        ? message
        : 'Something went wrong.';
  }

  @override
  String toString() => sentence;
}

/// What an entry in a listing is.
enum HostEntryKind { file, dir }

/// One entry of a folder listing.
class HostEntry {
  const HostEntry({
    required this.name,
    required this.kind,
    this.size,
    this.hidden = false,
  });

  final String name;
  final HostEntryKind kind;
  final int? size;
  final bool hidden;

  bool get isDir => kind == HostEntryKind.dir;
}

/// One folder as `files.list` reports it.
class HostListing {
  const HostListing({
    required this.path,
    this.parent,
    this.entries = const [],
    this.truncated = false,
  });

  final String path;

  /// The folder above; absent at a root.
  final String? parent;
  final List<HostEntry> entries;

  /// The host has more entries than [entries].
  final bool truncated;
}

/// One text file as `files.read` reports it.
class HostFile {
  const HostFile({
    required this.path,
    required this.text,
    required this.size,
    required this.version,
  });

  final String path;
  final String text;
  final int size;

  /// The version to pass back when saving.
  final String version;
}

/// The host's `files.list`, `files.read` and `files.save` calls over a raw
/// request function, which works for both a local and a paired host.
class HostFiles {
  const HostFiles(this.rawRequest);

  final RawRequest rawRequest;

  /// Lists [path], or the chat's project folder when [sessionId] is given,
  /// else the host's home folder.
  Future<HostListing> list({String? sessionId, String? path}) async {
    final result = await _call('files.list', {
      'session_id': ?sessionId,
      'path': ?path,
    });
    final listedPath = result['path'];
    final entries = result['entries'];
    if (listedPath is! String || entries is! List) {
      throw const FilesError(
        FilesErrorKind.other,
        hostMessage: 'The host sent an unexpected reply.',
      );
    }
    final parent = result['parent'];
    return HostListing(
      path: listedPath,
      parent: parent is String && parent.isNotEmpty ? parent : null,
      entries: [
        for (final entry in entries)
          if (entry is Map &&
              entry['name'] is String &&
              entry['kind'] is String)
            HostEntry(
              name: entry['name']! as String,
              kind: entry['kind'] == 'dir'
                  ? HostEntryKind.dir
                  : HostEntryKind.file,
              size: switch (entry['size']) {
                final int size => size,
                final num size => size.toInt(),
                _ => null,
              },
              hidden: entry['hidden'] == true,
            ),
      ],
      truncated: result['truncated'] == true,
    );
  }

  /// Reads one whole text file.
  Future<HostFile> read({String? sessionId, required String path}) async {
    final result = await _call('files.read', {
      'session_id': ?sessionId,
      'path': path,
    });
    final shown = result['path'];
    final text = result['text'];
    final size = result['size'];
    final version = result['version'];
    if (shown is! String ||
        text is! String ||
        size is! num ||
        version is! String) {
      throw const FilesError(
        FilesErrorKind.other,
        hostMessage: 'The host sent an unexpected reply.',
      );
    }
    return HostFile(
      path: shown,
      text: text,
      size: size.toInt(),
      version: version,
    );
  }

  /// Saves [text] to [path] and returns the new version.
  ///
  /// With [version] the host refuses when the file changed since that version;
  /// without it the host overwrites.
  Future<String> save({
    String? sessionId,
    required String path,
    required String text,
    String? version,
  }) async {
    final result = await _call('files.save', {
      'session_id': ?sessionId,
      'path': path,
      'text': text,
      'version': ?version,
    });
    final saved = result['version'];
    if (saved is! String) {
      throw const FilesError(
        FilesErrorKind.other,
        hostMessage: 'The host sent an unexpected reply.',
      );
    }
    return saved;
  }

  Future<Map<String, Object?>> _call(
    String method,
    Map<String, Object?> params,
  ) async {
    final Object? result;
    try {
      result = await rawRequest(method, params);
    } on RpcRefusal catch (error) {
      throw FilesError(_kindOf(error.code), hostMessage: error.message);
    } on Object catch (_) {
      throw const FilesError(
        FilesErrorKind.other,
        hostMessage: 'The host did not answer.',
      );
    }
    if (result is Map<String, Object?>) return result;
    throw const FilesError(
      FilesErrorKind.other,
      hostMessage: 'The host sent an unexpected reply.',
    );
  }

  static FilesErrorKind _kindOf(int code) => switch (code) {
    -32020 => FilesErrorKind.missing,
    -32021 => FilesErrorKind.isFolder,
    -32022 => FilesErrorKind.tooLarge,
    -32023 => FilesErrorKind.notText,
    -32024 => FilesErrorKind.changed,
    -32025 => FilesErrorKind.noPermission,
    -32601 => FilesErrorKind.oldHost,
    _ => FilesErrorKind.other,
  };
}
