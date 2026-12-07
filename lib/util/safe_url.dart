import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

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
