import 'dart:io';

import 'package:MCCompanion/util/app_files.dart';
import 'package:MCCompanion/util/user_servers.dart';
import 'package:MCCompanion/util/user_servers_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakePaths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _FakePaths(this.documents, this.support);

  final String documents;
  final String support;

  @override
  Future<String?> getApplicationDocumentsPath() async => documents;

  @override
  Future<String?> getApplicationSupportPath() async => support;
}

void main() {
  late Directory root;
  late Directory documents;
  late Directory support;

  setUpAll(() async {
    root = await Directory.systemTemp.createTemp('mcc_app_files');
    documents = await Directory('${root.path}/documents').create();
    support = Directory('${root.path}/support');
    PathProviderPlatform.instance = _FakePaths(documents.path, support.path);
    SharedPreferences.setMockInitialValues({
      'connector_default_server': 'old.example.com:19132',
    });
  });

  tearDownAll(() => root.delete(recursive: true));

  UserServer server(String name) =>
      UserServer(name: name, address: '$name.example.com', port: 19132);

  test('servers are moved from the documents folder on first use', () async {
    final legacy = File('${documents.path}/user_servers.json');
    await legacy.writeAsString(
      '[{"name":"Old","address":"old.example.com","port":19132}]',
    );

    final servers = await UserServersStorage.loadServers();

    expect(servers.map((s) => s.name), ['Old']);
    expect(File('${support.path}/user_servers.json').existsSync(), isTrue);
    expect(legacy.existsSync(), isTrue);
    expect((await UserServersStorage.loadDefaultServer())?.name, 'Old');
  });

  test('changes made at the same time are all kept', () async {
    await Future.wait([
      UserServersStorage.addServer(server('a')),
      UserServersStorage.addServer(server('b')),
      UserServersStorage.addServer(server('c')),
    ]);

    final names = (await UserServersStorage.loadServers()).map((s) => s.name);
    expect(names, containsAll(['Old', 'a', 'b', 'c']));
    expect(names.length, 4);
    expect((await UserServersStorage.loadDefaultServer())?.name, 'Old');
    expect(
      await AppFiles.read('user_servers.json'),
      contains('"default":"old.example.com:19132"'),
    );
  });

  test('a write leaves no temporary file behind', () async {
    await AppFiles.write('scratch.json', '{"ok":true}');

    expect(await AppFiles.read('scratch.json'), '{"ok":true}');
    expect(File('${support.path}/scratch.json.tmp').existsSync(), isFalse);
  });

  test('an unreadable list is never overwritten', () async {
    await AppFiles.write('user_servers.json', 'not json');

    await expectLater(
      UserServersStorage.addServer(server('d')),
      throwsA(isA<FormatException>()),
    );
    expect(await AppFiles.read('user_servers.json'), 'not json');
  });

  test(
    'the default server follows an edit and is cleared on removal',
    () async {
      await AppFiles.write('user_servers.json', '[]');
      await UserServersStorage.addServer(server('e'));
      await UserServersStorage.setDefaultServer(server('e'));

      await UserServersStorage.updateServer(0, server('f'));
      expect((await UserServersStorage.loadDefaultServer())?.name, 'f');

      await UserServersStorage.removeServer(0);
      expect(await UserServersStorage.loadDefaultServer(), isNull);
    },
  );
}
