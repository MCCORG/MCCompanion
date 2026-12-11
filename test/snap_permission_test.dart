import 'dart:io';

import 'package:MCCompanion/l10n/app_localizations.dart';
import 'package:MCCompanion/services/snap_permission_service.dart';
import 'package:MCCompanion/widgets/dialogs/snap_permission_dialog.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const snapEnv = {
    'SNAP': '/snap/mccompanion/25',
    'SNAP_NAME': 'mccompanion',
    'SNAP_INSTANCE_NAME': 'mccompanion',
  };

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('SnapPermissionService.isSnapEnvironment', () {
    test('returns false on non-Linux even when SNAP is set', () {
      expect(
        SnapPermissionService.isSnapEnvironment(
          isLinux: false,
          environment: snapEnv,
        ),
        isFalse,
      );
    });

    test('returns false on Linux when SNAP is absent or empty', () {
      expect(
        SnapPermissionService.isSnapEnvironment(
          isLinux: true,
          environment: const {},
        ),
        isFalse,
      );
      expect(
        SnapPermissionService.isSnapEnvironment(
          isLinux: true,
          environment: const {'SNAP': ''},
        ),
        isFalse,
      );
    });

    test('returns true on Linux when SNAP is non-empty', () {
      expect(
        SnapPermissionService.isSnapEnvironment(
          isLinux: true,
          environment: snapEnv,
        ),
        isTrue,
      );
    });
  });

  group('SnapPermissionService.connectCommandFor', () {
    test('falls back to mccompanion when environment has no snap name', () {
      expect(
        SnapPermissionService.connectCommandFor(environment: const {}),
        'sudo snap connect mccompanion:network-manager',
      );
    });

    test('uses SNAP_INSTANCE_NAME for parallel snap installations', () {
      expect(
        SnapPermissionService.connectCommandFor(
          environment: const {
            'SNAP_NAME': 'mccompanion',
            'SNAP_INSTANCE_NAME': 'mccompanion_beta',
          },
        ),
        'sudo snap connect mccompanion_beta:network-manager',
      );
    });

    test('rejects invalid snap names and falls back to default', () {
      expect(
        SnapPermissionService.connectCommandFor(
          environment: const {'SNAP_INSTANCE_NAME': 'bad; rm -rf /'},
        ),
        'sudo snap connect mccompanion:network-manager',
      );
    });
  });

  group('SnapPermissionService.isNetworkManagerConnected', () {
    test('returns true without invoking snapctl outside Snap', () async {
      var called = false;
      final connected = await SnapPermissionService.isNetworkManagerConnected(
        isLinux: true,
        environment: const {},
        processRunner: (exe, args) async {
          called = true;
          return ProcessResult(0, 1, '', '');
        },
      );
      expect(connected, isTrue);
      expect(called, isFalse);
    });

    test('returns true when snapctl exits 0', () async {
      String? capturedExe;
      List<String>? capturedArgs;
      final connected = await SnapPermissionService.isNetworkManagerConnected(
        isLinux: true,
        environment: snapEnv,
        processRunner: (exe, args) async {
          capturedExe = exe;
          capturedArgs = args;
          return ProcessResult(0, 0, '', '');
        },
      );
      expect(connected, isTrue);
      expect(capturedExe, 'snapctl');
      expect(capturedArgs, ['is-connected', 'network-manager']);
    });

    test('returns false when snapctl exits 1 with empty stderr', () async {
      final connected = await SnapPermissionService.isNetworkManagerConnected(
        isLinux: true,
        environment: snapEnv,
        processRunner: (exe, args) async => ProcessResult(0, 1, '', ''),
      );
      expect(connected, isFalse);
    });

    test('fails open when snapctl exits 1 with an error on stderr', () async {
      final connected = await SnapPermissionService.isNetworkManagerConnected(
        isLinux: true,
        environment: snapEnv,
        processRunner: (exe, args) async =>
            ProcessResult(0, 1, '', 'error: cannot get without a context'),
      );
      expect(connected, isTrue);
    });

    test('fails open when snapctl throws ProcessException', () async {
      final connected = await SnapPermissionService.isNetworkManagerConnected(
        isLinux: true,
        environment: snapEnv,
        processRunner: (exe, args) =>
            throw const ProcessException('snapctl', ['is-connected']),
      );
      expect(connected, isTrue);
    });
  });

  group('SnapPermissionService.shouldShowNetworkManagerPrompt', () {
    test(
      'returns true when in Snap, disconnected, and not dismissed',
      () async {
        final show = await SnapPermissionService.shouldShowNetworkManagerPrompt(
          isLinux: true,
          environment: snapEnv,
          processRunner: (exe, args) async => ProcessResult(0, 1, '', ''),
        );
        expect(show, isTrue);
      },
    );

    test('returns false when already connected', () async {
      final show = await SnapPermissionService.shouldShowNetworkManagerPrompt(
        isLinux: true,
        environment: snapEnv,
        processRunner: (exe, args) async => ProcessResult(0, 0, '', ''),
      );
      expect(show, isFalse);
    });

    test('returns false and skips snapctl after permanent dismissal', () async {
      await SnapPermissionService.dismissNetworkManagerPrompt();
      var called = false;
      final show = await SnapPermissionService.shouldShowNetworkManagerPrompt(
        isLinux: true,
        environment: snapEnv,
        processRunner: (exe, args) async {
          called = true;
          return ProcessResult(0, 1, '', '');
        },
      );
      expect(show, isFalse);
      expect(called, isFalse);
    });
  });

  group('SnapPermissionDialog', () {
    Widget buildHarness({
      Locale locale = const Locale('en'),
      String command = 'sudo snap connect mccompanion:network-manager',
      Future<void> Function()? onDismissPermanently,
    }) {
      return MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () => SnapPermissionDialog.show(
                  context,
                  command: command,
                  onDismissPermanently: onDismissPermanently,
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('copies command to clipboard and updates button label', (
      tester,
    ) async {
      String? copiedText;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'Clipboard.setData') {
              copiedText = (call.arguments as Map)['text'] as String?;
            }
            return null;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      await tester.pumpWidget(buildHarness());
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Optional Snap permission'), findsOneWidget);
      expect(
        find.text('sudo snap connect mccompanion:network-manager'),
        findsOneWidget,
      );

      await tester.tap(find.text('Copy'));
      await tester.pump();

      expect(copiedText, 'sudo snap connect mccompanion:network-manager');
      expect(find.text('Copied'), findsOneWidget);

      // Closing while the 2-second reset timer is active must cleanly cancel it.
      await tester.tap(find.text('Continue Anyway'));
      await tester.pumpAndSettle();
      expect(find.byType(SnapPermissionDialog), findsNothing);
    });

    testWidgets('Continue Anyway closes dialog without persisting dismissal', (
      tester,
    ) async {
      await tester.pumpWidget(buildHarness());
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Continue Anyway'));
      await tester.pumpAndSettle();

      expect(find.byType(SnapPermissionDialog), findsNothing);
      final stillShows =
          await SnapPermissionService.shouldShowNetworkManagerPrompt(
            isLinux: true,
            environment: snapEnv,
            processRunner: (exe, args) async => ProcessResult(0, 1, '', ''),
          );
      expect(stillShows, isTrue);
    });

    testWidgets("Don't show again persists dismissal and closes dialog", (
      tester,
    ) async {
      await tester.pumpWidget(buildHarness());
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.tap(find.text("Don't show again"));
      await tester.pumpAndSettle();

      expect(find.byType(SnapPermissionDialog), findsNothing);
      final showsAfter =
          await SnapPermissionService.shouldShowNetworkManagerPrompt(
            isLinux: true,
            environment: snapEnv,
            processRunner: (exe, args) async => ProcessResult(0, 1, '', ''),
          );
      expect(showsAfter, isFalse);
    });

    testWidgets('renders Turkish locale without overflow on narrow viewport', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildHarness(locale: const Locale('tr')));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('İsteğe bağlı Snap izni'), findsOneWidget);
      expect(find.text('Bir daha gösterme'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
