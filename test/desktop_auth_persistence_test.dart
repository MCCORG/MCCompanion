import 'dart:convert';
import 'dart:io';

import 'package:MCCompanion/services/auth_service.dart';
import 'package:MCCompanion/util/app_files.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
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
    TestWidgetsFlutterBinding.ensureInitialized();
    root = await Directory.systemTemp.createTemp('mcc_desktop_auth');
    documents = await Directory('${root.path}/documents').create();
    support = Directory('${root.path}/support');
    PathProviderPlatform.instance = _FakePaths(documents.path, support.path);
  });

  setUp(() async {
    AuthService.debugUseDesktopAuthOverride = true;
    AuthService.debugHttpClient = null;
    AuthService.debugWebAuthHandler = null;
    AuthService.debugReadSessionFile = null;
    AuthService.debugWriteSessionFile = null;
    AuthService.debugDeleteSessionFile = null;
    AuthService.debugWriteSessionPref = null;
    AuthService.debugClearDesktopPrefs = null;
    AuthService.debugSignOutWindowsSdk = null;
    AuthService.resetDesktopStateForTesting();
    SharedPreferences.setMockInitialValues({});
    await AppFiles.delete('desktop_auth_session.json');
  });

  tearDown(() async {
    AuthService.debugHttpClient = null;
    AuthService.debugWebAuthHandler = null;
    AuthService.debugReadSessionFile = null;
    AuthService.debugWriteSessionFile = null;
    AuthService.debugDeleteSessionFile = null;
    AuthService.debugWriteSessionPref = null;
    AuthService.debugClearDesktopPrefs = null;
    AuthService.debugSignOutWindowsSdk = null;
    AuthService.debugUseDesktopAuthOverride = null;
    AuthService.resetDesktopStateForTesting();
  });

  tearDownAll(() => root.delete(recursive: true));

  test(
    'email sign-in persists session atomically and restores after restart',
    () async {
      AuthService.debugHttpClient = MockClient((req) async {
        if (req.url.path.endsWith('accounts:signInWithPassword')) {
          return http.Response(
            jsonEncode({
              'localId': 'uid-email-1',
              'email': 'steve@example.com',
              'idToken': 'id-token-1',
              'refreshToken': 'refresh-token-1',
              'expiresIn': '3600',
            }),
            200,
          );
        }
        if (req.url.path.endsWith('accounts:lookup')) {
          return http.Response(
            jsonEncode({
              'users': [
                {'emailVerified': false},
              ],
            }),
            200,
          );
        }
        if (req.url.host == 'securetoken.googleapis.com') {
          expect(req.body, contains('refresh_token=refresh-token-1'));
          return http.Response(
            jsonEncode({
              'id_token': 'id-token-2',
              'refresh_token': 'refresh-token-2',
              'expires_in': '3600',
            }),
            200,
          );
        }
        return http.Response('unexpected ${req.url}', 500);
      });

      await AuthService.signInWithEmail('steve@example.com', 'secret123');

      expect(AuthService.currentUser?.uid, 'uid-email-1');
      expect(AuthService.currentUser?.email, 'steve@example.com');
      expect(AuthService.currentUser?.emailVerified, isFalse);
      expect(
        File('${support.path}/desktop_auth_session.json').existsSync(),
        isTrue,
      );
      expect(
        File('${support.path}/desktop_auth_session.json.tmp').existsSync(),
        isFalse,
      );

      // Simulate cold restart (clear in-memory state only).
      AuthService.resetDesktopStateForTesting();
      expect(AuthService.currentUser, isNull);

      await AuthService.restoreDesktopSession();
      expect(AuthService.currentUser?.uid, 'uid-email-1');
      expect(AuthService.currentUser?.email, 'steve@example.com');
      expect(AuthService.currentUser?.emailVerified, isFalse);

      // First token fetch after restart exchanges refresh token and persists rotation.
      final refreshedToken = await AuthService.getIdToken();
      expect(refreshedToken, 'id-token-2');
      final persisted = jsonDecode(
        (await AppFiles.read('desktop_auth_session.json'))!,
      ) as Map<String, dynamic>;
      expect(persisted['refreshToken'], 'refresh-token-2');
    },
  );

  test(
    'desktop Google sign-in uses PKCE OAuth and persists across restarts',
    () async {
      String? capturedVerifier;
      String? capturedRedirect;

      AuthService.debugWebAuthHandler = (url, callbackUrlScheme) async {
        final uri = Uri.parse(url);
        expect(uri.host, 'accounts.google.com');
        expect(uri.queryParameters['code_challenge_method'], 'S256');
        final state = uri.queryParameters['state']!;
        return '$callbackUrlScheme?code=auth-code-xyz&state=$state';
      };

      AuthService.debugHttpClient = MockClient((req) async {
        if (req.url.path == '/api/auth/desktop/google') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          expect(body['code'], 'auth-code-xyz');
          capturedVerifier = body['codeVerifier'] as String?;
          capturedRedirect = body['redirectUri'] as String?;
          return http.Response(
            jsonEncode({
              'localId': 'uid-google-1',
              'email': 'alex@gmail.com',
              'idToken': 'google-id-1',
              'refreshToken': 'google-refresh-1',
              'expiresIn': '3600',
            }),
            200,
          );
        }
        if (req.url.path.endsWith('accounts:lookup')) {
          return http.Response(
            jsonEncode({
              'users': [
                {'emailVerified': true},
              ],
            }),
            200,
          );
        }
        return http.Response('unexpected ${req.url}', 500);
      });

      await AuthService.signInWithGoogle();

      expect(capturedVerifier, isNotNull);
      expect(capturedVerifier!.length, 64);
      expect(capturedRedirect, startsWith('http://localhost:'));
      expect(AuthService.currentUser?.uid, 'uid-google-1');
      expect(AuthService.currentUser?.email, 'alex@gmail.com');

      // Simulate cold restart.
      AuthService.resetDesktopStateForTesting();
      await AuthService.restoreDesktopSession();

      expect(AuthService.currentUser?.uid, 'uid-google-1');
      expect(AuthService.currentUser?.email, 'alex@gmail.com');
      expect(AuthService.currentUser?.emailVerified, isTrue);
    },
  );

  test('cancelling desktop Google sign-in returns cleanly', () async {
    AuthService.debugWebAuthHandler = (url, callbackUrlScheme) async {
      throw PlatformException(code: 'CANCELED', message: 'User canceled login');
    };

    await AuthService.signInWithGoogle();
    expect(AuthService.currentUser, isNull);
  });

  test(
    'legacy SharedPreferences desktop session migrates to AppFiles on restore',
    () async {
      SharedPreferences.setMockInitialValues({
        'desktop_auth_refresh_token': 'legacy-refresh-1',
        'desktop_auth_uid': 'uid-legacy-1',
        'desktop_auth_email': 'legacy@example.com',
      });

      await AuthService.restoreDesktopSession();

      expect(AuthService.currentUser?.uid, 'uid-legacy-1');
      expect(AuthService.currentUser?.email, 'legacy@example.com');

      final persisted = await AppFiles.read('desktop_auth_session.json');
      expect(persisted, isNotNull);
      final map = jsonDecode(persisted!) as Map<String, dynamic>;
      expect(map['uid'], 'uid-legacy-1');
      expect(map['refreshToken'], 'legacy-refresh-1');
      expect(map['email'], 'legacy@example.com');

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('desktop_auth_refresh_token'), isNull);
      expect(prefs.getString('desktop_auth_uid'), isNull);
      expect(prefs.getString('desktop_auth_email'), isNull);
    },
  );

  test(
    'signOut clears persisted session so restart stays signed out',
    () async {
      await AppFiles.write(
        'desktop_auth_session.json',
        jsonEncode({
          'uid': 'uid-out-1',
          'refreshToken': 'refresh-out-1',
          'email': 'out@example.com',
          'emailVerified': true,
        }),
      );
      SharedPreferences.setMockInitialValues({
        'desktop_auth_refresh_token': 'stale-refresh',
        'desktop_auth_uid': 'stale-uid',
      });

      await AuthService.restoreDesktopSession();
      expect(AuthService.currentUser?.uid, 'uid-out-1');

      await AuthService.signOut();
      expect(AuthService.currentUser, isNull);
      expect(await AppFiles.read('desktop_auth_session.json'), isNull);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('desktop_auth_refresh_token'), isNull);
      expect(prefs.getString('desktop_auth_uid'), isNull);

      // Simulate restart after sign-out.
      AuthService.resetDesktopStateForTesting();
      await AuthService.restoreDesktopSession();
      expect(AuthService.currentUser, isNull);
    },
  );

  test('non-JSON captive portal 401 does not wipe saved session, while Firebase rejection does', () async {
    await AppFiles.write(
      'desktop_auth_session.json',
      jsonEncode({
        'uid': 'uid-net-1',
        'refreshToken': 'refresh-net-1',
        'email': 'net@example.com',
        'emailVerified': true,
      }),
    );
    await AuthService.restoreDesktopSession();

    // Captive portal HTML 401 should NOT erase the session.
    AuthService.debugHttpClient = MockClient(
      (_) async => http.Response('<html>Login to WiFi</html>', 401),
    );
    expect(await AuthService.getIdToken(), isNull);
    expect(AuthService.currentUser?.uid, 'uid-net-1');
    expect(await AppFiles.read('desktop_auth_session.json'), isNotNull);

    // Genuine Firebase invalid refresh token rejection SHOULD clear session.
    AuthService.debugHttpClient = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'error': {'code': 400, 'message': 'INVALID_REFRESH_TOKEN'},
        }),
        400,
      ),
    );
    expect(await AuthService.getIdToken(), isNull);
    expect(AuthService.currentUser, isNull);
    expect(await AppFiles.read('desktop_auth_session.json'), isNull);
  });

  test('reload persists updated emailVerified state across restarts', () async {
    await AppFiles.write(
      'desktop_auth_session.json',
      jsonEncode({
        'uid': 'uid-verify-1',
        'refreshToken': 'refresh-verify-1',
        'email': 'verify@example.com',
        'emailVerified': false,
      }),
    );

    AuthService.debugHttpClient = MockClient((req) async {
      if (req.url.host == 'securetoken.googleapis.com') {
        return http.Response(
          jsonEncode({
            'id_token': 'id-verify-1',
            'refresh_token': 'refresh-verify-1',
            'expires_in': '3600',
          }),
          200,
        );
      }
      if (req.url.path.endsWith('accounts:lookup')) {
        return http.Response(
          jsonEncode({
            'users': [
              {'emailVerified': true},
            ],
          }),
          200,
        );
      }
      return http.Response('unexpected ${req.url}', 500);
    });

    await AuthService.restoreDesktopSession();
    expect(AuthService.currentUser?.emailVerified, isFalse);

    await AuthService.currentUser!.reload();
    expect(AuthService.currentUser?.emailVerified, isTrue);

    AuthService.resetDesktopStateForTesting();
    await AuthService.restoreDesktopSession();
    expect(AuthService.currentUser?.emailVerified, isTrue);
  });

  test('failed session-file deletion on signOut keeps user signed out across restarts', () async {
    await AppFiles.write(
      'desktop_auth_session.json',
      jsonEncode({
        'uid': 'uid-locked-1',
        'refreshToken': 'refresh-locked-1',
        'email': 'locked@example.com',
        'emailVerified': true,
        'updatedAt': 1000,
      }),
    );
    await AuthService.restoreDesktopSession();
    expect(AuthService.currentUser?.uid, 'uid-locked-1');

    // Simulate locked session file: both delete and overwrite fail during signOut.
    AuthService.debugDeleteSessionFile = () async =>
        throw const FileSystemException('file locked');
    AuthService.debugWriteSessionFile = (_) async =>
        throw const FileSystemException('file locked');

    await AuthService.signOut();
    expect(AuthService.currentUser, isNull);
    // Stale file is still on disk.
    expect(await AppFiles.read('desktop_auth_session.json'), isNotNull);

    // On next restart, logout marker overrides stale file and keeps user signed out.
    AuthService.resetDesktopStateForTesting();
    await AuthService.restoreDesktopSession();
    expect(AuthService.currentUser, isNull);

    // Once file unlocks, a subsequent restart cleans up the stale file.
    AuthService.debugDeleteSessionFile = null;
    AuthService.debugWriteSessionFile = null;
    await AuthService.restoreDesktopSession();
    expect(AuthService.currentUser, isNull);
    expect(await AppFiles.read('desktop_auth_session.json'), isNull);
  });

  test('newer preferences fallback overrides stale session file after write failure', () async {
    await AppFiles.write(
      'desktop_auth_session.json',
      jsonEncode({
        'uid': 'uid-old-1',
        'refreshToken': 'refresh-old-1',
        'email': 'old@example.com',
        'emailVerified': true,
        'updatedAt': 1000,
      }),
    );

    // Simulate file write failing when signing into a newer account;
    // the prior durable session file must NOT be deleted during fallback.
    var deleteCalled = false;
    AuthService.debugWriteSessionFile = (_) async =>
        throw const FileSystemException('disk write blocked');
    AuthService.debugDeleteSessionFile = () async {
      deleteCalled = true;
    };
    AuthService.debugHttpClient = MockClient((req) async {
      if (req.url.path.endsWith('accounts:signInWithPassword')) {
        return http.Response(
          jsonEncode({
            'localId': 'uid-new-2',
            'email': 'new@example.com',
            'idToken': 'id-new-2',
            'refreshToken': 'refresh-new-2',
            'expiresIn': '3600',
          }),
          200,
        );
      }
      if (req.url.path.endsWith('accounts:lookup')) {
        return http.Response(
          jsonEncode({
            'users': [
              {'emailVerified': true},
            ],
          }),
          200,
        );
      }
      if (req.url.host == 'securetoken.googleapis.com') {
        expect(req.body, contains('refresh_token=refresh-new-2'));
        return http.Response(
          jsonEncode({
            'id_token': 'id-new-3',
            'refresh_token': 'refresh-new-3',
            'expires_in': '3600',
          }),
          200,
        );
      }
      return http.Response('unexpected ${req.url}', 500);
    });

    await AuthService.signInWithEmail('new@example.com', 'secret123');

    // Prior durable file is retained (not deleted), while single serialized fallback pref holds newer uid-new-2.
    expect(deleteCalled, isFalse);
    expect(
      await AppFiles.read('desktop_auth_session.json'),
      contains('uid-old-1'),
    );
    final prefs = await SharedPreferences.getInstance();
    final serializedFallback = prefs.getString('desktop_auth_session_v1');
    expect(serializedFallback, isNotNull);
    expect(serializedFallback, contains('uid-new-2'));
    expect(prefs.getString('desktop_auth_uid'), isNull);
    expect(prefs.getString('desktop_auth_refresh_token'), isNull);

    // Simulate cold restart with file writes working again: newer fallback wins & heals file.
    AuthService.debugWriteSessionFile = null;
    AuthService.debugDeleteSessionFile = null;
    AuthService.resetDesktopStateForTesting();
    await AuthService.restoreDesktopSession();

    expect(AuthService.currentUser?.uid, 'uid-new-2');
    expect(AuthService.currentUser?.email, 'new@example.com');
    expect(
      await AppFiles.read('desktop_auth_session.json'),
      contains('uid-new-2'),
    );
    expect(await AuthService.getIdToken(), 'id-new-3');
  });

  test('restoring a persisted REST session and permanent refresh rejection clear legacy Windows SDK user', () async {
    var sdkSignOuts = 0;
    AuthService.debugSignOutWindowsSdk = () async {
      sdkSignOuts++;
    };

    await AppFiles.write(
      'desktop_auth_session.json',
      jsonEncode({
        'uid': 'uid-rest-1',
        'refreshToken': 'refresh-rest-1',
        'email': 'rest@example.com',
        'emailVerified': true,
      }),
    );

    await AuthService.restoreDesktopSession();
    expect(AuthService.currentUser?.uid, 'uid-rest-1');
    expect(sdkSignOuts, 1);

    AuthService.debugHttpClient = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'error': {'code': 400, 'message': 'TOKEN_EXPIRED'},
        }),
        400,
      ),
    );
    expect(await AuthService.getIdToken(), isNull);
    expect(AuthService.currentUser, isNull);
    expect(sdkSignOuts, 2);
  });

  test('signOut retains durable file logout marker when preference cleanup fails and surfaces total failure', () async {
    SharedPreferences.setMockInitialValues({
      'desktop_auth_session_v1': jsonEncode({
        'uid': 'uid-pref-1',
        'refreshToken': 'refresh-pref-1',
        'email': 'pref@example.com',
        'emailVerified': true,
        'updatedAt': 1000,
      }),
    });
    await AuthService.restoreDesktopSession();
    expect(AuthService.currentUser?.uid, 'uid-pref-1');

    // Re-seed stale fallback pref and make preference cleanup fail during signOut.
    SharedPreferences.setMockInitialValues({
      'desktop_auth_session_v1': jsonEncode({
        'uid': 'uid-pref-1',
        'refreshToken': 'refresh-pref-1',
        'email': 'pref@example.com',
        'emailVerified': true,
        'updatedAt': 1000,
      }),
    });
    AuthService.debugClearDesktopPrefs = () async =>
        throw const FileSystemException('prefs locked');

    await AuthService.signOut();
    expect(AuthService.currentUser, isNull);
    // Logout marker must be retained in the session file because prefs cleanup failed.
    final marker = await AppFiles.read('desktop_auth_session.json');
    expect(marker, isNotNull);
    expect(marker, contains('"cleared":true'));

    // Next launch honors the file logout marker and stays signed out despite stale prefs.
    AuthService.resetDesktopStateForTesting();
    await AuthService.restoreDesktopSession();
    expect(AuthService.currentUser, isNull);
    // Marker still retained while prefs remain locked.
    expect(await AppFiles.read('desktop_auth_session.json'), isNotNull);

    // Once prefs unlock, next restore clears both stale prefs and the marker file.
    AuthService.debugClearDesktopPrefs = null;
    await AuthService.restoreDesktopSession();
    expect(AuthService.currentUser, isNull);
    expect(await AppFiles.read('desktop_auth_session.json'), isNull);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('desktop_auth_session_v1'), isNull);

    // If BOTH file and preferences fail during signOut, signOut surfaces the error.
    AuthService.debugWriteSessionFile = (_) async =>
        throw const FileSystemException('file write locked');
    AuthService.debugDeleteSessionFile = () async =>
        throw const FileSystemException('file delete locked');
    AuthService.debugClearDesktopPrefs = () async =>
        throw const FileSystemException('prefs clear locked');
    AuthService.debugWriteSessionPref = (_) async =>
        throw const FileSystemException('prefs write locked');

    await expectLater(AuthService.signOut(), throwsA(isA<StateError>()));
  });

  test('unreadable locked session file preserves preferences logout marker until deleted', () async {
    await AppFiles.write(
      'desktop_auth_session.json',
      jsonEncode({
        'uid': 'uid-unreadable-1',
        'refreshToken': 'refresh-unreadable-1',
        'email': 'locked@example.com',
        'emailVerified': true,
        'updatedAt': 1000,
      }),
    );
    SharedPreferences.setMockInitialValues({
      'desktop_auth_session_v1': jsonEncode({
        'cleared': true,
        'updatedAt': 2000,
      }),
    });

    // Simulate Windows locking the stale file so both read and delete fail.
    AuthService.debugReadSessionFile = () async =>
        throw const FileSystemException('file locked for read');
    AuthService.debugDeleteSessionFile = () async =>
        throw const FileSystemException('file locked for delete');

    await AuthService.restoreDesktopSession();
    expect(AuthService.currentUser, isNull);
    // Logout marker in preferences MUST remain intact while file is locked.
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('desktop_auth_session_v1'), isNotNull);

    // Once the file unlocks on a later launch, it must stay signed out and clean up both.
    AuthService.debugReadSessionFile = null;
    AuthService.debugDeleteSessionFile = null;
    AuthService.resetDesktopStateForTesting();
    await AuthService.restoreDesktopSession();
    expect(AuthService.currentUser, isNull);
    expect(await AppFiles.read('desktop_auth_session.json'), isNull);
    expect(prefs.getString('desktop_auth_session_v1'), isNull);
  });

  test('unreadable session file defers restore and migration so stale prefs cannot override a file logout marker', () async {
    await AppFiles.write(
      'desktop_auth_session.json',
      jsonEncode({'cleared': true, 'updatedAt': 2000}),
    );
    SharedPreferences.setMockInitialValues({
      'desktop_auth_session_v1': jsonEncode({
        'uid': 'uid-stale-pref-1',
        'refreshToken': 'refresh-stale-pref-1',
        'email': 'stale@example.com',
        'emailVerified': true,
        'updatedAt': 1000,
      }),
    });

    var writeCalled = false;
    AuthService.debugReadSessionFile = () async =>
        throw const FileSystemException('file temporarily unreadable');
    AuthService.debugWriteSessionFile = (_) async {
      writeCalled = true;
    };

    await AuthService.restoreDesktopSession();
    expect(AuthService.currentUser, isNull);
    expect(writeCalled, isFalse);
    // Both stores are preserved untouched until both can be read.
    expect(
      await AppFiles.read('desktop_auth_session.json'),
      contains('"cleared":true'),
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('desktop_auth_session_v1'), isNotNull);

    // Once file becomes readable, logout marker wins and cleans up both stores.
    AuthService.debugReadSessionFile = null;
    AuthService.debugWriteSessionFile = null;
    AuthService.resetDesktopStateForTesting();
    await AuthService.restoreDesktopSession();
    expect(AuthService.currentUser, isNull);
    expect(await AppFiles.read('desktop_auth_session.json'), isNull);
    expect(prefs.getString('desktop_auth_session_v1'), isNull);
  });

  test('failed Windows SDK sign-out retains durable logout marker until SDK cleanup succeeds', () async {
    await AppFiles.write(
      'desktop_auth_session.json',
      jsonEncode({
        'uid': 'uid-sdk-1',
        'refreshToken': 'refresh-sdk-1',
        'email': 'sdk@example.com',
        'emailVerified': true,
        'updatedAt': 1000,
      }),
    );
    await AuthService.restoreDesktopSession();
    expect(AuthService.currentUser?.uid, 'uid-sdk-1');

    // Windows SDK sign-out throws during signOut().
    AuthService.debugSignOutWindowsSdk = () async =>
        throw Exception('sdk sign-out failed');

    await AuthService.signOut();
    expect(AuthService.currentUser, isNull);
    final marker = await AppFiles.read('desktop_auth_session.json');
    expect(marker, isNotNull);
    expect(marker, contains('"cleared":true'));

    // Next restart while SDK sign-out still fails keeps the marker intact.
    AuthService.resetDesktopStateForTesting();
    await AuthService.restoreDesktopSession();
    expect(AuthService.currentUser, isNull);
    expect(
      await AppFiles.read('desktop_auth_session.json'),
      contains('"cleared":true'),
    );

    // Once SDK sign-out succeeds on a later restart, marker is cleaned up.
    var sdkCleared = false;
    AuthService.debugSignOutWindowsSdk = () async {
      sdkCleared = true;
    };
    AuthService.resetDesktopStateForTesting();
    await AuthService.restoreDesktopSession();
    expect(AuthService.currentUser, isNull);
    expect(sdkCleared, isTrue);
    expect(await AppFiles.read('desktop_auth_session.json'), isNull);
  });
}
