// Host paths as text. The host may run Windows or another system, so this
// never uses the device's own path rules or dart:io.

/// One step from a path's root to its last part.
typedef HostPathPart = ({String label, String path});

final _drive = RegExp(r'^[A-Za-z]:');
final _driveName = RegExp(r'^[A-Za-z]:[\\/]?$');
final _slashes = RegExp(r'[\\/]+');

/// Whether [name] is a Windows drive root such as `C:` or `C:\`.
bool isDriveName(String name) => _driveName.hasMatch(name);

bool _isWindows(String path) {
  return path.startsWith(r'\') || _drive.hasMatch(path);
}

bool _isUnc(String path) {
  return path.startsWith(r'\\');
}

List<String> _split(String path, RegExp pattern) =>
    path.split(pattern).where((part) => part.isNotEmpty).toList();

/// Joins [name] inside [folder] with the host's separator.
///
/// A [name] that is already an absolute path, including a drive such as
/// `C:\` at the drive root, stays as it is. Only [folder] decides whether
/// the join is a Windows or a Unix one; a name with a colon or a backslash
/// inside a Unix folder is one plain Unix name.
String join(String folder, String name) {
  if (name.isEmpty) return folder;
  if (name.startsWith('/')) return name;
  if (folder == '/' && _driveName.hasMatch(name)) return name;
  if (folder.isEmpty) return name;
  if (_isWindows(folder)) {
    var base = folder;
    while (base.length > 1 && (base.endsWith(r'\') || base.endsWith('/'))) {
      base = base.substring(0, base.length - 1);
    }
    while (name.startsWith(r'\') || name.startsWith('/')) {
      name = name.substring(1);
    }
    if (name.isEmpty) return folder;
    return '$base\\$name';
  }
  var base = folder;
  while (base.length > 1 && base.endsWith('/')) {
    base = base.substring(0, base.length - 1);
  }
  return base == '/' ? '/$name' : '$base/$name';
}

/// Whether [path] is absolute on its host: a Unix `/` path, a Windows drive
/// path or a UNC path.
bool isAbsolute(String path) =>
    path.startsWith('/') || path.startsWith(r'\') || _drive.hasMatch(path);

/// The breadcrumb from the root to the last part of [path].
///
/// A Windows drive path starts with "This PC" pointing at `/`. A UNC path
/// starts with its share, `\\server\share`, and a Unix path with `/`.
List<HostPathPart> parts(String path) {
  if (path.isEmpty) return const [];
  if (_isUnc(path)) {
    final segments = _split(path, _slashes);
    if (segments.length < 2) {
      return [(label: path, path: path)];
    }
    final share = '\\\\${segments[0]}\\${segments[1]}';
    final result = <HostPathPart>[(label: share, path: share)];
    var current = share;
    for (final segment in segments.skip(2)) {
      current = '$current\\$segment';
      result.add((label: segment, path: current));
    }
    return result;
  }
  if (_drive.hasMatch(path)) {
    final drive = '${path[0]}:\\';
    final rest = path.substring(2).replaceFirst(RegExp(r'^[\\/]+'), '');
    final segments = _split(rest, _slashes);
    final result = <HostPathPart>[
      (label: 'This PC', path: '/'),
      (label: drive, path: drive),
    ];
    var current = drive;
    for (final segment in segments) {
      current = current.endsWith(r'\')
          ? '$current$segment'
          : '$current\\$segment';
      result.add((label: segment, path: current));
    }
    return result;
  }
  final segments = _split(path, RegExp('/'));
  final result = <HostPathPart>[(label: '/', path: '/')];
  var current = '';
  for (final segment in segments) {
    current = '$current/$segment';
    result.add((label: segment, path: current));
  }
  return result;
}

/// The last part's name, or the root itself when [path] is a root.
String nameOf(String path) {
  final all = parts(path);
  return all.isEmpty ? path : all.last.label;
}
