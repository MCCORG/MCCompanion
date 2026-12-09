import 'dart:convert';
import 'dart:io';

import 'package:MCCompanion/l10n/app_localizations.dart';
import 'package:MCCompanion/screens/manage_servers_screen.dart';
import 'package:MCCompanion/util/user_servers.dart';
import 'package:MCCompanion/util/user_servers_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
  late Directory directory;
  late String documentsPath;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('server_save_test');
    documentsPath = directory.path;
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProvider, (call) async {
          if (call.method == 'getApplicationDocumentsDirectory') {
            return documentsPath;
          }
          return null;
        });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProvider, null);
    await directory.delete(recursive: true);
  });

  Future<void> showForm(
    WidgetTester tester, {
    int? editingIndex,
    required VoidCallback onSaved,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: AddEditServerScreen(
            editingIndex: editingIndex,
            onSaved: onSaved,
            onCancel: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  test('add and edit do not overwrite unreadable server data', () async {
    final file = File('${directory.path}/user_servers.json');
    await file.writeAsString('invalid json');
    final server = UserServer(
      name: 'Test',
      address: 'example.com',
      port: 19132,
    );

    await expectLater(
      UserServersStorage.addServer(server),
      throwsFormatException,
    );
    await expectLater(
      UserServersStorage.updateServer(0, server),
      throwsFormatException,
    );
    expect(await file.readAsString(), 'invalid json');
  });

  testWidgets('failed add preserves details and can be retried', (tester) async {
    var saved = 0;
    await showForm(tester, onSaved: () => saved++);
    await tester.enterText(find.byType(TextField).at(0), 'My server');
    await tester.enterText(find.byType(TextField).at(1), 'example.com');
    documentsPath = '${directory.path}/missing';

    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(saved, 0);
    expect(
      find.textContaining('Check file and folder permissions'),
      findsOneWidget,
    );
    expect(find.text('My server'), findsOneWidget);
    expect(find.text('example.com'), findsOneWidget);

    await tester.pump(const Duration(seconds: 9));
    await tester.pumpAndSettle();
    documentsPath = directory.path;
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(saved, 1);
    final servers = jsonDecode(
      await File('${directory.path}/user_servers.json').readAsString(),
    ) as List<dynamic>;
    expect(servers.single['name'], 'My server');
    expect(servers.single['address'], 'example.com');
  });

  testWidgets('failed edit does not report success', (tester) async {
    final file = File('${directory.path}/user_servers.json');
    await file.writeAsString(
      jsonEncode([
        {'name': 'Original', 'address': 'example.com', 'port': 19132},
      ]),
    );
    var saved = 0;
    await showForm(tester, editingIndex: 0, onSaved: () => saved++);
    await tester.enterText(find.byType(TextField).at(0), 'Updated');

    var calls = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProvider, (call) async {
          if (call.method == 'getApplicationDocumentsDirectory') {
            return ++calls == 1 ? directory.path : '${directory.path}/missing';
          }
          return null;
        });

    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(saved, 0);
    expect(
      find.textContaining('Check file and folder permissions'),
      findsOneWidget,
    );
    expect(find.text('Updated'), findsOneWidget);
    expect(jsonDecode(await file.readAsString())[0]['name'], 'Original');
    await tester.pump(const Duration(seconds: 9));
    await tester.pumpAndSettle();
  });
}
