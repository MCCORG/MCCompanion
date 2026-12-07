final RegExp _deepLinkUsername = RegExp(r'^[A-Za-z0-9_]{1,32}$');

bool isValidDeepLinkUsername(String value) => _deepLinkUsername.hasMatch(value);
