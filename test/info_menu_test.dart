import 'package:MCCompanion/l10n/app_localizations.dart';
import 'package:MCCompanion/mobile/navigation/info_menu.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrapSheet({
  VoidCallback? onFeedback,
  Future<void> Function()? openStoreListing,
}) {
  return MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: Align(
        alignment: Alignment.bottomCenter,
        child: InfoSheetContent(
          onClose: () {},
          onFeedback: onFeedback,
          openStoreListing: openStoreListing,
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('hides Rate MCCompanion tile on Linux', (tester) async {
    await tester.pumpWidget(_wrapSheet(onFeedback: () {}));
    await tester.pumpAndSettle();

    expect(find.text('Rate MCCompanion'), findsNothing);
    expect(find.text('SUPPORT'), findsOneWidget);

    await tester.pumpWidget(_wrapSheet());
    await tester.pumpAndSettle();

    expect(find.text('Rate MCCompanion'), findsNothing);
    expect(find.text('SUPPORT'), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets(
    'shows Rate MCCompanion tile on Android, iOS, macOS, and Windows',
    (tester) async {
      var calls = 0;
      await tester.pumpWidget(
        _wrapSheet(
          onFeedback: () {},
          openStoreListing: () async {
            calls++;
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Rate MCCompanion'), findsOneWidget);

      await tester.tap(find.text('Rate MCCompanion'));
      await tester.pumpAndSettle();

      expect(calls, 1);
      expect(tester.takeException(), isNull);
    },
    variant: const TargetPlatformVariant(<TargetPlatform>{
      TargetPlatform.android,
      TargetPlatform.iOS,
      TargetPlatform.macOS,
      TargetPlatform.windows,
    }),
  );

  testWidgets(
    'catches store errors thrown by openStoreListing without crashing',
    (tester) async {
      var attempts = 0;
      await tester.pumpWidget(
        _wrapSheet(
          openStoreListing: () async {
            attempts++;
            if (attempts == 1) {
              throw PlatformException(
                code: 'store_error',
                message: 'Play Store unavailable',
              );
            }
            throw UnsupportedError('Store not supported');
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Rate MCCompanion'));
      await tester.pumpAndSettle();
      expect(attempts, 1);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Rate MCCompanion'));
      await tester.pumpAndSettle();
      expect(attempts, 2);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
}
