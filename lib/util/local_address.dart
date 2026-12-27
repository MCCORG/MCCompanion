bool isLocalServerAddress(String input) {
  var host = input.trim().toLowerCase();
  if (host.startsWith('[') && host.endsWith(']')) {
    host = host.substring(1, host.length - 1);
  }
  if (host.endsWith('.')) host = host.substring(0, host.length - 1);
  if (host.isEmpty) return false;

  if (host == 'localhost' ||
      host.endsWith('.localhost') ||
      host.endsWith('.local') ||
      host.endsWith('.lan') ||
      host.endsWith('.home.arpa')) {
    return true;
  }

  final parts = host.split('.');
  if (parts.length == 4) {
    final o = parts.map(int.tryParse).toList();
    if (o.every((v) => v != null && v >= 0 && v <= 255)) {
      final a = o[0]!, b = o[1]!;
      return a == 0 ||
          a == 10 ||
          a == 127 ||
          (a == 100 && b >= 64 && b <= 127) ||
          (a == 169 && b == 254) ||
          (a == 172 && b >= 16 && b <= 31) ||
          (a == 192 && b == 168) ||
          (a == 198 && (b == 18 || b == 19)) ||
          a >= 224;
    }
    return false;
  }

  if (host.contains(':')) {
    if (host == '::' || host == '::1') return true;
    final first = host.split(':').first;
    if (first.isEmpty) return false;
    final value = int.tryParse(first, radix: 16);
    if (value == null) return false;
    return (value & 0xfe00) == 0xfc00 ||
        (value & 0xffc0) == 0xfe80 ||
        (value & 0xff00) == 0xff00;
  }
  return false;
}
