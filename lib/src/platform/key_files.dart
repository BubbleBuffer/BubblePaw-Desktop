// The pickers and the clipboard that the device key pages use. Platform
// adapters, so the pages stay free of plugins and tests pass fakes.

import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

/// A key file that could not be placed; [message] is for the person.
class KeyFileException implements Exception {
  const KeyFileException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The Downloads folder for a person at [home], or null when unknown.
///
/// Windows: `%USERPROFILE%\Downloads`. Elsewhere: `XDG_DOWNLOAD_DIR` from
/// `~/.config/user-dirs.dirs` ([userDirs] is that file's text), else
/// `~/Downloads`.
String? downloadsPath({
  required bool windows,
  required Map<String, String> env,
  String? userDirs,
}) {
  if (windows) {
    final profile = env['USERPROFILE'];
    if (profile == null || profile.isEmpty) return null;
    return '$profile\\Downloads';
  }
  final home = env['HOME'];
  if (home == null || home.isEmpty) return null;
  final line = RegExp(
    r'^\s*XDG_DOWNLOAD_DIR\s*=\s*"?([^"\r\n]+?)"?\s*$',
    multiLine: true,
  ).firstMatch(userDirs ?? '');
  final dir = line
      ?.group(1)
      ?.replaceFirst(r'$HOME', home)
      .replaceAll(RegExp(r'/+$'), '');
  // XDG sets the folder to $HOME itself when there is none.
  if (dir == null || dir.isEmpty || dir == home) return '$home/Downloads';
  return dir;
}

/// The key file name next to [name] that [exists] says is free: [name]
/// itself, else `<base> (2).bpkey`, `(3)` and so on. Null when 99 are taken.
Future<String?> freeKeyFileName(
  String name,
  Future<bool> Function(String name) exists,
) async {
  if (!await exists(name)) return name;
  final base = name.endsWith('.bpkey')
      ? name.substring(0, name.length - '.bpkey'.length)
      : name;
  for (var n = 2; n < 100; n++) {
    final candidate = '$base ($n).bpkey';
    if (!await exists(candidate)) return candidate;
  }
  return null;
}

/// Saves an exported key file as a new file named like [suggestedName] in the
/// Downloads folder and returns its path. Throws [KeyFileException] when the
/// folder is missing.
Future<String> saveKeyFileToDownloads(
  String suggestedName,
  Uint8List contents,
) async {
  String? userDirs;
  final home = Platform.environment['HOME'];
  if (!Platform.isWindows && home != null) {
    try {
      userDirs = await File('$home/.config/user-dirs.dirs').readAsString();
    } on Object {
      // Without the file, ~/Downloads is the answer.
    }
  }
  final folder = downloadsPath(
    windows: Platform.isWindows,
    env: Platform.environment,
    userDirs: userDirs,
  );
  if (folder == null || !await Directory(folder).exists()) {
    throw const KeyFileException(
      'Could not find the Downloads folder. The key file was not saved.',
    );
  }
  return writeKeyFile(folder, suggestedName, contents);
}

/// Writes [contents] to a new file named like [suggestedName] in [folder] and
/// returns its path. An existing file is never replaced, only the owner can
/// read the file (on Windows the folder's permissions apply), and a failed
/// write leaves nothing behind.
Future<String> writeKeyFile(
  String folder,
  String suggestedName,
  Uint8List contents,
) async {
  final sep = Platform.isWindows ? r'\' : '/';
  final name = await freeKeyFileName(
    suggestedName,
    (candidate) async =>
        await FileSystemEntity.type('$folder$sep$candidate') !=
        FileSystemEntityType.notFound,
  );
  if (name == null) {
    throw const KeyFileException(
      'Downloads already holds too many key files with this name. '
      'The key file was not saved.',
    );
  }
  final file = File('$folder$sep$name');
  await file.create(exclusive: true);
  try {
    if (!Platform.isWindows) {
      final chmod = await Process.run('chmod', ['600', file.path]);
      if (chmod.exitCode != 0) {
        throw FileSystemException('could not protect the file', file.path);
      }
    }
    await file.writeAsBytes(contents, flush: true);
  } on Object {
    await file.delete();
    rethrow;
  }
  return file.path;
}

/// Asks for a key file to import; null when the person cancels.
Future<String?> pickKeyFilePath() async {
  final file = await openFile(
    acceptedTypeGroups: const [
      XTypeGroup(label: 'BubblePaw device key', extensions: ['bpkey']),
    ],
    confirmButtonText: 'Import',
  );
  return file?.path;
}

/// Asks for the `cloudflared` program to use; null when the person cancels.
/// Other systems name it without an extension, so only Windows filters.
Future<String?> pickCloudflaredPath() async {
  final file = await openFile(
    acceptedTypeGroups: [
      if (Platform.isWindows)
        const XTypeGroup(label: 'cloudflared', extensions: ['exe']),
    ],
    confirmButtonText: 'Choose',
  );
  return file?.path;
}

/// Puts [text] on the clipboard.
Future<void> copyToClipboard(String text) =>
    Clipboard.setData(ClipboardData(text: text));
