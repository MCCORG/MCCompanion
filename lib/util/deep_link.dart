/// Registration allows `[a-z0-9_]{3,20}`. Deep links are a little more
/// lenient so older accounts keep working, but `/`, `.`, `?`, `#` and `%`
/// can never get through, so a link cannot steer an API request elsewhere.
final RegExp _deepLinkUsername = RegExp(r'^[A-Za-z0-9_]{1,32}$');

/// Whether [value], taken from a deep link, is acceptable as a username.
bool isValidDeepLinkUsername(String value) => _deepLinkUsername.hasMatch(value);
