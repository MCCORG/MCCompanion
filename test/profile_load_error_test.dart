import 'dart:async';

import 'package:MCCompanion/l10n/app_localizations.dart';
import 'package:MCCompanion/models/user_model.dart';
import 'package:MCCompanion/screens/profile_screen.dart';
import 'package:MCCompanion/services/user_service.dart';
import 'package:MCCompanion/widgets/profile/profile_auth_views.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

SocialInit socialInit({UserModel? user}) => (
  user: user,
  friends: const <FriendModel>[],
  friendRequests: const <FriendRequest>[],
  unreadMessageCount: 0,
  unreadNotifCount: 0,
);

Widget wrap(Widget child, {Locale locale = const Locale('en')}) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Builder(
    builder: (context) => Localizations.override(
      context: context,
      locale: locale,
      delegates: const [AppLocalizations.delegate],
      child: Scaffold(body: child),
    ),
  ),
);

void main() {
  testWidgets('ProfileLoadErrorView shows connection error and invokes retry', (
    tester,
  ) async {
    var retries = 0;
    await tester.pumpWidget(
      wrap(ProfileLoadErrorView(onRetry: () => retries++)),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('No connection. Check your internet and try again.'),
      findsOneWidget,
    );
    expect(find.text('Try again'), findsOneWidget);

    await tester.tap(find.text('Try again'));
    await tester.pump();
    expect(retries, 1);
  });

  testWidgets('ProfileLoadErrorView only blames the connection when offline', (
    tester,
  ) async {
    for (final (failure, text) in [
      (SocialInitFailure.blocked, 'Your IP or account is blocked'),
      (SocialInitFailure.server, 'Something went wrong'),
    ]) {
      await tester.pumpWidget(
        wrap(ProfileLoadErrorView(onRetry: () {}, failure: failure)),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining(text), findsOneWidget);
      expect(find.textContaining('No connection'), findsNothing);
    }
  });

  test('a 403 for a missing profile is not a failure', () {
    final answer = UserService.readSocialInitError(
      403,
      '{"error":"not_registered"}',
    );
    expect(answer.failure, isNull);
    expect(answer.init, isNotNull);
    expect(answer.init!.user, isNull);
  });

  test('a banned address and other errors are told apart', () {
    SocialInitFailure? failure(int status, String body) =>
        UserService.readSocialInitError(status, body).failure;

    expect(failure(403, '{"error":"forbidden"}'), SocialInitFailure.blocked);
    expect(failure(403, '<html></html>'), SocialInitFailure.server);
    expect(failure(429, '{"error":"rate_limited"}'), SocialInitFailure.server);
    expect(failure(502, ''), SocialInitFailure.server);
  });

  testWidgets(
    'init == null shows ProfileLoadErrorView and keeps isNotRegistered false',
    (tester) async {
      final authCtrl = StreamController<Object?>();
      addTearDown(authCtrl.close);
      final key = GlobalKey<ProfileScreenState>();

      await tester.pumpWidget(
        wrap(
          ProfileScreen(
            key: key,
            authStream: authCtrl.stream,
            isSignedIn: () => true,
            socialInitLoader: () async => null,
            invalidateMe: () {},
          ),
        ),
      );

      authCtrl.add('signed-in');
      await tester.pumpAndSettle();

      expect(find.byType(ProfileLoadErrorView), findsOneWidget);
      expect(find.byType(ProfileNotRegisteredView), findsNothing);
      expect(key.currentState!.isNotRegistered, isFalse);
    },
  );

  testWidgets(
    'init.user == null shows ProfileNotRegisteredView and sets isNotRegistered true',
    (tester) async {
      final authCtrl = StreamController<Object?>();
      addTearDown(authCtrl.close);
      final key = GlobalKey<ProfileScreenState>();

      await tester.pumpWidget(
        wrap(
          ProfileScreen(
            key: key,
            authStream: authCtrl.stream,
            isSignedIn: () => true,
            socialInitLoader: () async => socialInit(user: null),
            invalidateMe: () {},
          ),
        ),
      );

      authCtrl.add('signed-in');
      await tester.pumpAndSettle();

      expect(find.byType(ProfileNotRegisteredView), findsOneWidget);
      expect(find.byType(ProfileLoadErrorView), findsNothing);
      expect(key.currentState!.isNotRegistered, isTrue);
    },
  );

  testWidgets(
    'retry from loadError shows loading, reloads, and preserves post-login callback',
    (tester) async {
      final authCtrl = StreamController<Object?>();
      addTearDown(authCtrl.close);
      final key = GlobalKey<ProfileScreenState>();
      var signedIn = false;
      var invalidations = 0;
      var loggedInCalls = 0;
      var loadCalls = 0;
      final retryCompleter = Completer<SocialInit?>();

      await tester.pumpWidget(
        wrap(
          ProfileScreen(
            key: key,
            onLoggedIn: () => loggedInCalls++,
            authStream: authCtrl.stream,
            isSignedIn: () => signedIn,
            socialInitLoader: () {
              loadCalls++;
              return loadCalls == 1
                  ? Future.value(null)
                  : retryCompleter.future;
            },
            invalidateMe: () => invalidations++,
          ),
        ),
      );

      // Start signed out so _wasNotLoggedIn becomes true.
      authCtrl.add(null);
      await tester.pumpAndSettle();
      expect(find.byType(ProfileNotLoggedInView), findsOneWidget);

      // Sign in, but initial social-init fails (returns null).
      signedIn = true;
      authCtrl.add('signed-in');
      await tester.pumpAndSettle();
      expect(find.byType(ProfileLoadErrorView), findsOneWidget);
      expect(key.currentState!.isNotRegistered, isFalse);
      expect(loggedInCalls, 0);

      // Tap Try again: should show loading and call invalidateMe + loader again.
      await tester.tap(find.text('Try again'));
      await tester.pump();
      expect(invalidations, 1);
      expect(loadCalls, 2);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byType(ProfileLoadErrorView), findsNothing);

      // Complete retry with a valid registered user.
      retryCompleter.complete(
        socialInit(user: const UserModel(username: 'steve')),
      );
      await tester.idle();

      expect(key.currentState!.isNotRegistered, isFalse);
      expect(loggedInCalls, 1);

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'invalidated in-flight request returning null skips loadError when recheck is queued',
    (tester) async {
      final authCtrl = StreamController<Object?>();
      addTearDown(authCtrl.close);
      final key = GlobalKey<ProfileScreenState>();
      final firstLoad = Completer<SocialInit?>();
      final secondLoad = Completer<SocialInit?>();
      var loadCalls = 0;

      await tester.pumpWidget(
        wrap(
          ProfileScreen(
            key: key,
            authStream: authCtrl.stream,
            isSignedIn: () => true,
            socialInitLoader: () {
              loadCalls++;
              return loadCalls == 1 ? firstLoad.future : secondLoad.future;
            },
            invalidateMe: () {},
          ),
        ),
      );

      // Kick off first check; stays in loading while in-flight.
      authCtrl.add('signed-in');
      await tester.pump();
      expect(loadCalls, 1);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      // Queue a recheck while first request is still in-flight, then resolve
      // the invalidated first request with null.
      key.currentState!.recheckAuth();
      firstLoad.complete(null);
      await tester.pump();

      // Should NOT flash ProfileLoadErrorView while second check runs.
      expect(loadCalls, 2);
      expect(find.byType(ProfileLoadErrorView), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      // Resolving second check with unregistered user shows notRegistered.
      secondLoad.complete(socialInit(user: null));
      await tester.pumpAndSettle();
      expect(find.byType(ProfileNotRegisteredView), findsOneWidget);
      expect(key.currentState!.isNotRegistered, isTrue);
    },
  );
}
