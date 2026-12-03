import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

/// Turns a URL that came from outside the app (a server listing, an API
/// response) into something that is safe to hand to the operating system.
///
/// Only web links are allowed. Anything else, such as `file:`, `intent:`,
/// `ms-msdt:` or `search-ms:`, could start a local program through a
/// protocol handler, so it is rejected. A bare host like `discord.gg/abc` is
/// treated as https. Returns null when the value is not a usable web link.
Uri? safeWebUri(String? raw, {bool allowHttp = true}) {
  final text = raw?.trim() ?? '';
  if (text.isEmpty) return null;

  var uri = Uri.tryParse(text);
  if (uri == null) return null;
  if (!uri.hasScheme) {
    uri = Uri.tryParse('https://$text');
    if (uri == null) return null;
  }

  final scheme = uri.scheme.toLowerCase();
  final schemeOk = scheme == 'https' || (allowHttp && scheme == 'http');
  if (!schemeOk || uri.host.isEmpty || uri.userInfo.isNotEmpty) return null;
  return uri;
}

/// Opens [raw] in the external browser if [safeWebUri] accepts it.
/// Returns false instead of throwing when the link is rejected or fails.
Future<bool> openSafeWebUrl(String? raw, {bool allowHttp = true}) async {
  final uri = safeWebUri(raw, allowHttp: allowHttp);
  if (uri == null) {
    debugPrint('[openSafeWebUrl] rejected link: $raw');
    return false;
  }
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (e) {
    debugPrint('[openSafeWebUrl] $e');
    return false;
  }
}
