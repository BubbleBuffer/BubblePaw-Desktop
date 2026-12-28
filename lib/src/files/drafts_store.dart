// The store behind a host's unsaved file drafts, and the JSON it keeps.

import 'dart:convert';

/// Unsaved text for one path and the host version it started from.
class Draft {
  const Draft({required this.text, required this.version});

  final String text;
  final String? version;
}

/// Where one host's drafts live between runs.
abstract class DraftsStore {
  /// The drafts kept for the host; an unreadable file counts as empty.
  Future<Map<String, Draft>> load();

  /// Replaces the host's drafts with [drafts].
  Future<void> save(Map<String, Draft> drafts);

  /// Removes the host's drafts file.
  Future<void> remove();
}

/// The drafts as JSON text: one entry per path with text and version.
String encodeDrafts(Map<String, Draft> drafts) =>
    const JsonEncoder.withIndent('  ').convert({
      'drafts': [
        for (final entry in drafts.entries)
          {
            'path': entry.key,
            'text': entry.value.text,
            if (entry.value.version != null) 'version': entry.value.version,
          },
      ],
    });

/// Reads what [encodeDrafts] wrote; null when the text is not a drafts file.
Map<String, Draft>? decodeDrafts(String text) {
  final Object? json;
  try {
    json = jsonDecode(text);
  } on Object {
    return null;
  }
  if (json is! Map) return null;
  final list = json['drafts'];
  if (list is! List) return null;
  final drafts = <String, Draft>{};
  for (final item in list) {
    if (item is! Map) return null;
    final path = item['path'];
    final draftText = item['text'];
    final version = item['version'];
    if (path is! String || path.isEmpty || draftText is! String) return null;
    if (version != null && version is! String) return null;
    drafts[path] = Draft(text: draftText, version: version as String?);
  }
  return drafts;
}
