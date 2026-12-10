import 'dart:io';

import 'package:path_provider/path_provider.dart';

class AppFiles {
  AppFiles._();

  static Future<Directory>? _directory;
  static final Map<String, Future<File>> _files = {};
  static final Map<String, Future<void>> _writes = {};

  static Future<Directory> _dataDirectory() {
    final cached = _directory;
    if (cached != null) return cached;
    final created = () async {
      final directory = await getApplicationSupportDirectory();
      await directory.create(recursive: true);
      return directory;
    }();
    _directory = created;
    created.catchError((Object _) {
      if (identical(_directory, created)) _directory = null;
      return Directory("");
    });
    return created;
  }

  static Future<File> file(String name) {
    final cached = _files[name];
    if (cached != null) return cached;
    final prepared = _prepare(name);
    _files[name] = prepared;
    prepared.catchError((Object _) {
      if (identical(_files[name], prepared)) _files.remove(name);
      return File("");
    });
    return prepared;
  }

  static Future<T> exclusive<T>(String name, Future<T> Function() action) {
    final result = _settled(name).then((_) => action());
    _writes[name] = result.then((_) {}, onError: (Object _) {});
    return result;
  }

  static Future<String?> read(String name) async {
    await _settled(name);
    return readNow(name);
  }

  static Future<void> write(String name, String contents) =>
      exclusive(name, () => writeNow(name, contents));

  static Future<void> delete(String name) =>
      exclusive(name, () => deleteNow(name));

  static Future<String?> readNow(String name) async {
    final target = await file(name);
    if (!await target.exists()) return null;
    return target.readAsString();
  }

  static Future<void> writeNow(String name, String contents) =>
      _writeAtomically(name, contents);

  static Future<void> deleteNow(String name) async {
    final target = await file(name);
    if (await target.exists()) await target.delete();
  }

  static Future<void> _settled(String name) =>
      (_writes[name] ?? Future<void>.value()).catchError((Object _) {});

  static Future<void> _writeAtomically(String name, String contents) async {
    final target = await file(name);
    final temporary = File('${target.path}.tmp');
    try {
      await temporary.writeAsString(contents, flush: true);
      await temporary.rename(target.path);
    } catch (_) {
      try {
        if (await temporary.exists()) await temporary.delete();
      } catch (_) {}
      rethrow;
    }
  }

  static Future<File> _prepare(String name) async {
    final directory = await _dataDirectory();
    final target = File('${directory.path}${Platform.pathSeparator}$name');
    if (!await target.exists()) await _migrate(name, target);
    return target;
  }

  static Future<void> _migrate(String name, File target) async {
    final staging = File('${target.path}.migrate');
    try {
      final documents = await getApplicationDocumentsDirectory();
      if (documents.path == target.parent.path) return;
      final legacy = File('${documents.path}${Platform.pathSeparator}$name');
      if (!await legacy.exists()) return;
      await legacy.copy(staging.path);
      await staging.rename(target.path);
    } catch (_) {
      try {
        if (await staging.exists()) await staging.delete();
      } catch (_) {}
    }
  }
}
