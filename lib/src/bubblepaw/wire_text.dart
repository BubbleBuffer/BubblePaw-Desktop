/// The text of a host `content` field.
///
/// Host protocol 5 and later send message and tool-result content as a list of
/// blocks (`text`, `image`, `file`, ...); earlier hosts sent a plain string.
/// Text blocks are joined in order; blocks of any other (or unknown) kind
/// carry no text and are skipped.
String wireContent(Object? content) {
  if (content is String) return content;
  if (content is! List<Object?>) return '';
  final text = StringBuffer();
  for (final block in content) {
    if (block is Map<String, Object?> &&
        block['type'] == 'text' &&
        block['text'] is String) {
      text.write(block['text']! as String);
    }
  }
  return text.toString();
}
