// Which links the app hands to the operating system. Link targets come from
// models and hosts, and the system opens far more than web pages with them:
// programs, files, network shares and other apps' own commands.

/// [url] when it is safe to open: a web address with a host, or a mail
/// address. Null for every other scheme.
///
/// A mail link keeps its address only. The rest (subject, body, attach) is
/// passed on to a mail program, some of which attach local files from it.
Uri? safeLink(Uri url) => switch (url.scheme) {
  'http' || 'https' when url.host.isNotEmpty => url,
  'mailto' when _mailAddress.hasMatch(url.path) => Uri(
    scheme: 'mailto',
    path: url.path,
  ),
  _ => null,
};

final _mailAddress = RegExp(r'^[A-Za-z0-9._+\-]+@[A-Za-z0-9.\-]+$');
