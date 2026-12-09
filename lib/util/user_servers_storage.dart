import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'app_files.dart';
import 'user_servers.dart';

class _ServerList {
  _ServerList(this.servers, this.defaultKey);

  final List<UserServer> servers;
  String? defaultKey;
}

class UserServersStorage {
  static const String _fileName = 'user_servers.json';
  static const String _legacyDefaultPref = 'connector_default_server';

  static String _keyOf(UserServer s) => '${s.address}:${s.port}';

  static Future<List<UserServer>> loadServers() async {
    try {
      return (await _load()).servers;
    } catch (_) {
      return [];
    }
  }

  static Future<UserServer?> loadDefaultServer([
    List<UserServer>? servers,
  ]) async {
    final _ServerList list;
    try {
      list = await _load();
    } catch (_) {
      return null;
    }
    final key = list.defaultKey;
    if (key == null) return null;
    for (final server in servers ?? list.servers) {
      if (_keyOf(server) == key) return server;
    }
    return null;
  }

  static Future<bool> isDefaultServer(UserServer server) async {
    try {
      return (await _load()).defaultKey == _keyOf(server);
    } catch (_) {
      return false;
    }
  }

  static Future<void> setDefaultServer(UserServer? server) => _change((list) {
    list.defaultKey = server == null ? null : _keyOf(server);
    return true;
  });

  static Future<void> saveServers(List<UserServer> servers) => _change((list) {
    list.servers
      ..clear()
      ..addAll(servers);
    return true;
  });

  static Future<void> addServer(UserServer server) => _change((list) {
    list.servers.add(server);
    return true;
  });

  static Future<void> removeServer(int index) => _change((list) {
    if (index < 0 || index >= list.servers.length) return false;
    final removed = list.servers.removeAt(index);
    if (list.defaultKey == _keyOf(removed)) list.defaultKey = null;
    return true;
  });

  static Future<void> updateServer(int index, UserServer server) =>
      _change((list) {
        if (index < 0 || index >= list.servers.length) return false;
        if (list.defaultKey == _keyOf(list.servers[index])) {
          list.defaultKey = _keyOf(server);
        }
        list.servers[index] = server;
        return true;
      });

  static Future<_ServerList> _load() async =>
      _decode(await AppFiles.read(_fileName));

  static Future<void> _change(bool Function(_ServerList list) change) =>
      AppFiles.exclusive(_fileName, () async {
        final list = await _decode(await AppFiles.readNow(_fileName));
        if (!change(list)) return;
        await AppFiles.writeNow(_fileName, _encode(list));
      });

  static Future<_ServerList> _decode(String? contents) async {
    if (contents == null || contents.trim().isEmpty) {
      return _ServerList([], await _legacyDefault());
    }
    final decoded = jsonDecode(contents);
    if (decoded is List) {
      return _ServerList(_servers(decoded), await _legacyDefault());
    }
    if (decoded is Map<String, dynamic>) {
      final servers = decoded['servers'];
      final defaultKey = decoded['default'];
      return _ServerList(
        servers is List ? _servers(servers) : [],
        defaultKey is String ? defaultKey : null,
      );
    }
    throw const FormatException('Unexpected server list format');
  }

  static List<UserServer> _servers(List<dynamic> raw) =>
      raw.map((json) => UserServer.fromJson(json)).toList();

  static Future<String?> _legacyDefault() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_legacyDefaultPref);
  }

  static String _encode(_ServerList list) => jsonEncode({
    'servers': list.servers.map((s) => s.toJson()).toList(),
    'default': ?list.defaultKey,
  });
}
