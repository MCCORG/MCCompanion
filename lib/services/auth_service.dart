import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../constants/app_constants.dart';
import '../util/app_files.dart';
import 'user_service.dart';

import 'package:sign_in_with_apple/sign_in_with_apple.dart'
    show SignInWithApple, AppleIDAuthorizationScopes;

class AuthUser {
  final String uid;
  final String? email;
  final User? _sdkUser;
  final bool _restEmailVerified;

  const AuthUser._({
    required this.uid,
    this.email,
    this._sdkUser,
    this._restEmailVerified = true,
  });

  bool get emailVerified => _sdkUser?.emailVerified ?? _restEmailVerified;

  Future<void> reload() async {
    if (_sdkUser != null) {
      await _sdkUser.reload();
      return;
    }
    await AuthService._desktopReloadProfile();
  }

  Future<void> delete() async {
    if (_sdkUser != null) {
      await _sdkUser.delete();
    } else {
      await AuthService._desktopDeleteAccount();
    }
  }
}

class AuthService {
  static const _desktopApiKey = 'AIzaSyDagxbLCjjUSnEG-KpiPyrXVKSb9i6cxXQ';

  static final FirebaseAuth _auth = FirebaseAuth.instance;
  static Future<void>? _googleInit;

  static Future<void> _ensureGoogleSignIn() => _googleInit ??= GoogleSignIn
      .instance
      .initialize(
        serverClientId: '670852401318-1g70oikt58ouipfc09re6ik60odu5vhs.apps.googleusercontent.com',
      )
      .catchError((Object e) {
        _googleInit = null;
        throw e;
      });

  static final _desktopUserCtrl = StreamController<AuthUser?>.broadcast();
  static AuthUser? _desktopUser;
  static String? _desktopIdToken;
  static String? _desktopRefreshToken;
  static DateTime? _desktopTokenExpiry;
  static int _desktopSessionGen = 0;
  static int _lastPersistTimestamp = 0;
  static Future<void>? _desktopRefreshInFlight;
  static int? _desktopRefreshGen;

  @visibleForTesting
  static bool? debugUseDesktopAuthOverride;

  @visibleForTesting
  static http.Client? debugHttpClient;

  @visibleForTesting
  static Future<String> Function(String url, String callbackUrlScheme)?
  debugWebAuthHandler;

  @visibleForTesting
  static Future<void> Function(String contents)? debugWriteSessionFile;

  @visibleForTesting
  static Future<void> Function()? debugDeleteSessionFile;

  @visibleForTesting
  static Future<void> Function()? debugSignOutWindowsSdk;

  @visibleForTesting
  static void resetDesktopStateForTesting() {
    _desktopSessionGen++;
    _desktopUser = null;
    _desktopIdToken = null;
    _desktopRefreshToken = null;
    _desktopTokenExpiry = null;
    _desktopRefreshInFlight = null;
    _desktopRefreshGen = null;
  }

  static int _nextPersistTimestamp() {
    final now = DateTime.now().microsecondsSinceEpoch;
    final next = now > _lastPersistTimestamp ? now : _lastPersistTimestamp + 1;
    _lastPersistTimestamp = next;
    return next;
  }

  static void _observePersistTimestamp(int ts) {
    if (ts > _lastPersistTimestamp) _lastPersistTimestamp = ts;
  }

  static Future<void> _writeSessionFileNow(String contents) {
    final override = debugWriteSessionFile;
    if (override != null) return override(contents);
    return AppFiles.writeNow(_desktopSessionFile, contents);
  }

  static Future<void> _deleteSessionFileNow() {
    final override = debugDeleteSessionFile;
    if (override != null) return override();
    return AppFiles.deleteNow(_desktopSessionFile);
  }

  static Future<http.Response> _httpPost(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
  }) {
    final client = debugHttpClient;
    if (client != null) {
      return client.post(url, headers: headers, body: body);
    }
    return http.post(url, headers: headers, body: body);
  }

  static int _beginDesktopSessionTransition() {
    final gen = ++_desktopSessionGen;
    _desktopUser = null;
    _desktopIdToken = null;
    _desktopRefreshToken = null;
    _desktopTokenExpiry = null;
    _desktopRefreshInFlight = null;
    _desktopRefreshGen = null;
    return gen;
  }

  static bool get _usesDesktopAuth =>
      debugUseDesktopAuthOverride ?? (Platform.isWindows || Platform.isLinux);

  static const _desktopSessionFile = 'desktop_auth_session.json';
  static const _kDesktopRefresh = 'desktop_auth_refresh_token';
  static const _kDesktopUid = 'desktop_auth_uid';
  static const _kDesktopEmail = 'desktop_auth_email';
  static const _kDesktopEmailVerified = 'desktop_auth_email_verified';
  static const _kDesktopUpdatedAt = 'desktop_auth_updated_at';
  static const _kDesktopClearedAt = 'desktop_auth_cleared_at';

  static Future<void> _writeFallbackDesktopPrefs({
    required String uid,
    required String refreshToken,
    required bool emailVerified,
    required int updatedAt,
    String? email,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kDesktopRefresh, refreshToken);
    await prefs.setString(_kDesktopUid, uid);
    await prefs.setBool(_kDesktopEmailVerified, emailVerified);
    await prefs.setInt(_kDesktopUpdatedAt, updatedAt);
    await prefs.remove(_kDesktopClearedAt);
    if (email != null) {
      await prefs.setString(_kDesktopEmail, email);
    } else {
      await prefs.remove(_kDesktopEmail);
    }
  }

  static Future<void> _clearDesktopPrefs({int? clearedAt}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kDesktopRefresh);
      await prefs.remove(_kDesktopUid);
      await prefs.remove(_kDesktopEmail);
      await prefs.remove(_kDesktopEmailVerified);
      await prefs.remove(_kDesktopUpdatedAt);
      if (clearedAt != null) {
        await prefs.setInt(_kDesktopClearedAt, clearedAt);
      } else {
        await prefs.remove(_kDesktopClearedAt);
      }
    } catch (e) {
      debugPrint('[Auth] could not clear legacy session prefs: $e');
    }
  }

  static Future<void> _persistDesktopSession(int gen) async {
    final user = _desktopUser;
    final refresh = _desktopRefreshToken;
    await AppFiles.exclusive(_desktopSessionFile, () async {
      if (gen != _desktopSessionGen) return;
      final ts = _nextPersistTimestamp();
      if (user == null || refresh == null) {
        var fileCleared = false;
        try {
          await _deleteSessionFileNow();
          fileCleared = true;
        } catch (e) {
          debugPrint('[Auth] could not delete session file: $e');
          try {
            await _writeSessionFileNow(
              jsonEncode({'cleared': true, 'updatedAt': ts}),
            );
            fileCleared = true;
          } catch (overwriteError) {
            debugPrint(
              '[Auth] could not overwrite session file with logout marker: '
              '$overwriteError',
            );
          }
        }
        await _clearDesktopPrefs(clearedAt: fileCleared ? null : ts);
        return;
      }
      final payload = jsonEncode({
        'uid': user.uid,
        'refreshToken': refresh,
        'email': ?user.email,
        'emailVerified': user.emailVerified,
        'updatedAt': ts,
      });
      try {
        await _writeSessionFileNow(payload);
        await _clearDesktopPrefs();
      } catch (e) {
        debugPrint('[Auth] could not save session file, falling back: $e');
        try {
          await _deleteSessionFileNow();
        } catch (_) {}
        try {
          await _writeFallbackDesktopPrefs(
            uid: user.uid,
            refreshToken: refresh,
            email: user.email,
            emailVerified: user.emailVerified,
            updatedAt: ts,
          );
        } catch (prefError) {
          debugPrint('[Auth] could not save session: $prefError');
        }
      }
    });
  }

  static Future<
    ({
      ({String uid, String refreshToken, String? email, bool emailVerified})?
      session,
      bool cleared,
    })
  >
  _readPersistedDesktopSession(int gen) async {
    ({
      String uid,
      String refreshToken,
      String? email,
      bool emailVerified,
      int updatedAt,
    })?
    fileSession;
    var fileClearedAt = 0;

    try {
      final raw = await AppFiles.read(_desktopSessionFile);
      if (raw != null && raw.trim().isNotEmpty) {
        final decoded = _jsonObject(raw);
        final updatedAt = decoded?['updatedAt'] is int
            ? decoded!['updatedAt'] as int
            : 0;
        _observePersistTimestamp(updatedAt);
        if (decoded?['cleared'] == true) {
          fileClearedAt = updatedAt > 0 ? updatedAt : 1;
        } else {
          final uid = decoded?['uid'];
          final refresh = decoded?['refreshToken'];
          if (uid is String &&
              uid.isNotEmpty &&
              refresh is String &&
              refresh.isNotEmpty) {
            final email = decoded?['email'];
            final verified = decoded?['emailVerified'];
            fileSession = (
              uid: uid,
              refreshToken: refresh,
              email: email is String && email.isNotEmpty ? email : null,
              emailVerified: verified is bool ? verified : true,
              updatedAt: updatedAt,
            );
          }
        }
      }
    } catch (e) {
      debugPrint('[Auth] could not read session file: $e');
    }

    ({
      String uid,
      String refreshToken,
      String? email,
      bool emailVerified,
      int updatedAt,
    })?
    prefsSession;
    var prefsClearedAt = 0;

    try {
      final prefs = await SharedPreferences.getInstance();
      prefsClearedAt = prefs.getInt(_kDesktopClearedAt) ?? 0;
      _observePersistTimestamp(prefsClearedAt);
      final refresh = prefs.getString(_kDesktopRefresh);
      final uid = prefs.getString(_kDesktopUid);
      if (refresh != null &&
          refresh.isNotEmpty &&
          uid != null &&
          uid.isNotEmpty) {
        final updatedAt = prefs.getInt(_kDesktopUpdatedAt) ?? 0;
        _observePersistTimestamp(updatedAt);
        prefsSession = (
          uid: uid,
          refreshToken: refresh,
          email: prefs.getString(_kDesktopEmail),
          emailVerified: prefs.getBool(_kDesktopEmailVerified) ?? true,
          updatedAt: updatedAt,
        );
      }
    } catch (e) {
      debugPrint('[Auth] could not read session prefs: $e');
    }

    final clearedAt = fileClearedAt >= prefsClearedAt
        ? fileClearedAt
        : prefsClearedAt;
    if (clearedAt > 0) {
      if (fileSession != null && fileSession.updatedAt <= clearedAt) {
        fileSession = null;
      }
      if (prefsSession != null && prefsSession.updatedAt <= clearedAt) {
        prefsSession = null;
      }
    }

    if (fileSession == null && prefsSession == null) {
      if (clearedAt > 0) {
        try {
          await AppFiles.exclusive(_desktopSessionFile, () async {
            if (gen != _desktopSessionGen) return;
            await _deleteSessionFileNow();
            await _clearDesktopPrefs();
          });
        } catch (_) {}
      }
      return (session: null, cleared: clearedAt > 0);
    }

    final usePrefs =
        prefsSession != null &&
        (fileSession == null || prefsSession.updatedAt > fileSession.updatedAt);

    if (usePrefs) {
      final chosen = prefsSession;
      final syncTs = chosen.updatedAt > 0
          ? chosen.updatedAt
          : _nextPersistTimestamp();
      try {
        await AppFiles.exclusive(_desktopSessionFile, () async {
          if (gen != _desktopSessionGen) return;
          await _writeSessionFileNow(
            jsonEncode({
              'uid': chosen.uid,
              'refreshToken': chosen.refreshToken,
              'email': ?chosen.email,
              'emailVerified': chosen.emailVerified,
              'updatedAt': syncTs,
            }),
          );
          await _clearDesktopPrefs();
        });
      } catch (e) {
        debugPrint('[Auth] could not sync desktop session file: $e');
      }
      return (
        session: (
          uid: chosen.uid,
          refreshToken: chosen.refreshToken,
          email: chosen.email,
          emailVerified: chosen.emailVerified,
        ),
        cleared: false,
      );
    }

    final chosen = fileSession!;
    if (prefsSession != null || prefsClearedAt > 0) {
      await _clearDesktopPrefs();
    }
    return (
      session: (
        uid: chosen.uid,
        refreshToken: chosen.refreshToken,
        email: chosen.email,
        emailVerified: chosen.emailVerified,
      ),
      cleared: false,
    );
  }

  static Future<void> _signOutWindowsSdkQuietly() async {
    final override = debugSignOutWindowsSdk;
    if (override != null) {
      try {
        await override();
      } catch (e) {
        debugPrint('[Auth] Firebase sign-out failed: $e');
      }
      return;
    }
    if (!Platform.isWindows || debugUseDesktopAuthOverride != null) return;
    try {
      if (_auth.currentUser != null) {
        await _auth.signOut();
      }
    } catch (e) {
      debugPrint('[Auth] Firebase sign-out failed: $e');
    }
  }

  static Future<void> restoreDesktopSession() async {
    if (!_usesDesktopAuth || _desktopUser != null) return;
    final gen = _desktopSessionGen;

    final persisted = await _readPersistedDesktopSession(gen);
    if (gen != _desktopSessionGen || _desktopUser != null) return;
    final saved = persisted.session;
    if (saved != null) {
      _desktopRefreshToken = saved.refreshToken;
      _desktopUser = AuthUser._(
        uid: saved.uid,
        email: saved.email,
        restEmailVerified: saved.emailVerified,
      );
      _desktopUserCtrl.add(_desktopUser);
      await _signOutWindowsSdkQuietly();
      return;
    }
    if (persisted.cleared) {
      await _signOutWindowsSdkQuietly();
      return;
    }

    if (Platform.isWindows && debugUseDesktopAuthOverride == null) {
      try {
        final sdkUser = _auth.currentUser;
        if (sdkUser != null &&
            gen == _desktopSessionGen &&
            _desktopUser == null) {
          _desktopUser = AuthUser._(
            uid: sdkUser.uid,
            email: sdkUser.email,
            sdkUser: sdkUser,
          );
          _desktopUserCtrl.add(_desktopUser);
        }
      } catch (e) {
        debugPrint('[Auth] could not read Firebase user: $e');
      }
    }
  }

  static Future<void> _clearDesktopSession([int? gen]) async {
    if (gen != null && gen != _desktopSessionGen) return;
    final nextGen = _beginDesktopSessionTransition();
    UserService.invalidateMe();
    _desktopUserCtrl.add(null);
    await _persistDesktopSession(nextGen);
  }

  static const _desktopGoogleClientId = String.fromEnvironment(
    'GOOGLE_DESKTOP_CLIENT_ID',
    defaultValue: '670852401318-8hcni7869tgj4fhl2oolbqnrqqhc6qop.apps.googleusercontent.com',
  );
  static const _desktopCallbackPort = 8123;

  static bool get desktopGoogleAvailable => _desktopGoogleClientId.isNotEmpty;
  static bool get linuxGoogleAvailable => desktopGoogleAvailable;

  static Stream<AuthUser?> get userStream {
    if (_usesDesktopAuth) {
      return Stream<AuthUser?>.multi((controller) {
        controller.add(_desktopUser);
        final sub = _desktopUserCtrl.stream.listen(
          controller.add,
          onError: controller.addError,
          onDone: controller.close,
        );
        controller.onCancel = sub.cancel;
      });
    }
    return _auth.authStateChanges().map(
      (u) =>
          u == null ? null : AuthUser._(uid: u.uid, email: u.email, sdkUser: u),
    );
  }

  static AuthUser? get currentUser {
    if (_usesDesktopAuth) return _desktopUser;
    final u = _auth.currentUser;
    return u == null
        ? null
        : AuthUser._(uid: u.uid, email: u.email, sdkUser: u);
  }

  static Future<String?> getIdToken() async {
    if (_usesDesktopAuth) {
      if (_desktopUser == null) return null;
      final gen = _desktopSessionGen;
      final expiry = _desktopTokenExpiry;
      if (_desktopIdToken == null ||
          expiry == null ||
          DateTime.now().isAfter(expiry.subtract(const Duration(minutes: 5)))) {
        if (_desktopRefreshInFlight == null || _desktopRefreshGen != gen) {
          _desktopRefreshGen = gen;
          late final Future<void> created;
          created = _desktopRefreshIdToken(gen).whenComplete(() {
            if (identical(_desktopRefreshInFlight, created)) {
              _desktopRefreshInFlight = null;
              _desktopRefreshGen = null;
            }
          });
          _desktopRefreshInFlight = created;
        }
        await _desktopRefreshInFlight;
      }
      return _desktopSessionGen == gen ? _desktopIdToken : null;
    }
    try {
      return await _auth.currentUser?.getIdToken();
    } catch (_) {
      return null;
    }
  }

  static Future<void> signInWithEmail(String email, String password) async {
    if (_usesDesktopAuth) {
      await _desktopEmailAuth(email, password, signUp: false);
      return;
    }
    await _auth.signInWithEmailAndPassword(email: email, password: password);
  }

  static Future<void> createAccountWithEmail(
    String email,
    String password,
  ) async {
    if (_usesDesktopAuth) {
      await _desktopEmailAuth(email, password, signUp: true);
      return;
    }
    await _auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
  }

  static Future<void> signInWithGoogle() async {
    if (_usesDesktopAuth) return _desktopGoogleSignIn();
    await _ensureGoogleSignIn();
    final GoogleSignInAccount googleUser;
    try {
      googleUser = await GoogleSignIn.instance.authenticate();
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return;
      rethrow;
    }
    final idToken = googleUser.authentication.idToken;
    if (idToken == null) throw Exception('google-signin-failed');
    await _auth.signInWithCredential(
      GoogleAuthProvider.credential(idToken: idToken),
    );
  }

  static String _randomVerifier() {
    const chars =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';
    final rnd = Random.secure();
    return List.generate(64, (_) => chars[rnd.nextInt(chars.length)]).join();
  }

  static Future<void> _desktopGoogleSignIn() async {
    if (_desktopGoogleClientId.isEmpty) {
      throw Exception('google-signin-unavailable');
    }

    final verifier = _randomVerifier();
    final state = _randomVerifier();
    final challenge = base64Url
        .encode(sha256.convert(ascii.encode(verifier)).bytes)
        .replaceAll('=', '');
    final redirectUri = 'http://localhost:$_desktopCallbackPort';

    final authUrl = Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
      'client_id': _desktopGoogleClientId,
      'redirect_uri': redirectUri,
      'response_type': 'code',
      'scope': 'openid email profile',
      'code_challenge': challenge,
      'code_challenge_method': 'S256',
      'prompt': 'select_account',
      'state': state,
    });

    final String result;
    try {
      final handler = debugWebAuthHandler;
      result = handler != null
          ? await handler(authUrl.toString(), redirectUri)
          : await FlutterWebAuth2.authenticate(
              url: authUrl.toString(),
              callbackUrlScheme: redirectUri,
              options: const FlutterWebAuth2Options(useWebview: false),
            );
    } on PlatformException catch (e) {
      if (e.code == 'CANCELED') return;
      rethrow;
    }

    final params = Uri.parse(result).queryParameters;
    final code = params['code'];
    if (code == null) {
      if (params['error'] != null) throw Exception('google-signin-cancelled');
      return;
    }
    if (params['state'] != state) throw Exception('google-signin-failed');

    final res = await _httpPost(
      Uri.parse('${AppConstants.apiBase}/api/auth/desktop/google'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'code': code,
        'codeVerifier': verifier,
        'redirectUri': redirectUri,
      }),
    ).timeout(const Duration(seconds: 20));

    if (res.statusCode != 200) throw Exception('google-signin-failed');
    final body = _jsonObject(res.body);
    if (body == null) throw Exception('google-signin-failed');
    await _applyDesktopSession(body);
  }

  static Future<void> signInWithApple() async {
    if (_usesDesktopAuth) {
      final provider = OAuthProvider('apple.com')
        ..addScope('email')
        ..addScope('name');
      final result = await _auth.signInWithProvider(provider);
      final user = result.user;
      if (user == null) return;
      final gen = _beginDesktopSessionTransition();
      final token = await user.getIdToken();
      if (gen != _desktopSessionGen) return;
      _desktopIdToken = token;
      _desktopRefreshToken = null;
      _desktopTokenExpiry = DateTime.now().add(const Duration(hours: 1));
      _desktopUser = AuthUser._(
        uid: user.uid,
        email: user.email,
        sdkUser: user,
      );
      _desktopUserCtrl.add(_desktopUser);
      await _persistDesktopSession(gen);
      return;
    }
    final rawNonce = _generateNonce();
    final nonce = _sha256(rawNonce);

    final appleCredential = await SignInWithApple.getAppleIDCredential(
      scopes: [
        AppleIDAuthorizationScopes.email,
        AppleIDAuthorizationScopes.fullName,
      ],
      nonce: nonce,
    );

    final credential = OAuthProvider('apple.com').credential(
      idToken: appleCredential.identityToken,
      accessToken: appleCredential.authorizationCode,
      rawNonce: rawNonce,
    );

    await _auth.signInWithCredential(credential);
  }

  static String _generateNonce([int length = 32]) {
    const chars =
        '0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._';
    final random = Random.secure();
    return List.generate(
      length,
      (_) => chars[random.nextInt(chars.length)],
    ).join();
  }

  static String _sha256(String input) {
    final bytes = utf8.encode(input);
    return sha256.convert(bytes).toString();
  }

  static Future<bool> sendPasswordResetEmail(String email) async {
    try {
      final res = await http
          .post(
            Uri.parse('${AppConstants.apiBase}/api/auth/password-reset'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'email': email.trim()}),
          )
          .timeout(const Duration(seconds: 10));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  static Future<void> signOut() async {
    UserService.invalidateMe();
    if (_usesDesktopAuth) {
      await _clearDesktopSession();
      await _signOutWindowsSdkQuietly();
      return;
    }
    try {
      await _ensureGoogleSignIn();
      await GoogleSignIn.instance.signOut();
    } catch (e) {
      debugPrint('[Auth] Google sign-out failed: $e');
    }
    await _auth.signOut();
  }

  static Future<void> _desktopEmailAuth(
    String email,
    String password, {
    required bool signUp,
  }) async {
    final endpoint = signUp ? 'accounts:signUp' : 'accounts:signInWithPassword';

    final res = await _httpPost(
      Uri.parse(
        'https://identitytoolkit.googleapis.com/v1/$endpoint?key=$_desktopApiKey',
      ),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'email': email,
        'password': password,
        'returnSecureToken': true,
      }),
    ).timeout(const Duration(seconds: 15));

    final body = _jsonObject(res.body);
    if (body == null) {
      throw FirebaseAuthException(code: 'network-request-failed');
    }

    if (res.statusCode != 200) {
      final error = body['error'];
      final message = error is Map ? '${error['message'] ?? ''}' : '';
      throw _mapRestError(message, signUp: signUp);
    }

    await _applyDesktopSession(body, fallbackEmail: email);
  }

  static Map<String, dynamic>? _jsonObject(String text) {
    try {
      final decoded = jsonDecode(text);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  static Future<void> _applyDesktopSession(
    Map<String, dynamic> body, {
    String? fallbackEmail,
  }) async {
    final uid = body['localId'];
    final idToken = body['idToken'];
    if (uid is! String || uid.isEmpty || idToken is! String) {
      throw FirebaseAuthException(code: 'unknown');
    }
    final gen = _beginDesktopSessionTransition();
    final refreshToken = body['refreshToken'] as String?;
    final expiresIn = int.tryParse(body['expiresIn']?.toString() ?? '') ?? 3600;
    final expiry = DateTime.now().add(Duration(seconds: expiresIn));
    final verified = await _lookupEmailVerified(idToken) ?? true;
    if (gen != _desktopSessionGen) return;
    _desktopIdToken = idToken;
    _desktopRefreshToken = refreshToken;
    _desktopTokenExpiry = expiry;
    _desktopUser = AuthUser._(
      uid: uid,
      email: (body['email'] as String?) ?? fallbackEmail,
      restEmailVerified: verified,
    );
    _desktopUserCtrl.add(_desktopUser);
    await _persistDesktopSession(gen);
    await _signOutWindowsSdkQuietly();
  }

  static Future<bool?> _lookupEmailVerified(String idToken) async {
    try {
      final res = await _httpPost(
        Uri.parse(
          'https://identitytoolkit.googleapis.com/v1/accounts:lookup?key=$_desktopApiKey',
        ),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'idToken': idToken}),
      ).timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return null;
      final users = _jsonObject(res.body)?['users'];
      if (users is! List || users.isEmpty || users.first is! Map) return null;
      final verified = (users.first as Map)['emailVerified'];
      return verified is bool ? verified : null;
    } catch (_) {
      return null;
    }
  }

  static Future<void> _desktopReloadProfile() async {
    final gen = _desktopSessionGen;
    final user = _desktopUser;
    final token = await getIdToken();
    if (gen != _desktopSessionGen ||
        user == null ||
        token == null ||
        user._sdkUser != null) {
      return;
    }
    final verified = await _lookupEmailVerified(token);
    if (verified == null || gen != _desktopSessionGen || _desktopUser != user) {
      return;
    }
    final changed = verified != user.emailVerified;
    _desktopUser = AuthUser._(
      uid: user.uid,
      email: user.email,
      restEmailVerified: verified,
    );
    if (changed) {
      await _persistDesktopSession(gen);
    }
  }

  static bool _isPermanentRefreshRejection(
    int statusCode,
    Map<String, dynamic>? body,
  ) {
    if (statusCode != 400 && statusCode != 401) return false;
    final error = body?['error'];
    final message = switch (error) {
      Map m => '${m['message'] ?? ''}',
      String s => s,
      _ => '',
    }.toUpperCase();
    return const {
      'TOKEN_EXPIRED',
      'INVALID_REFRESH_TOKEN',
      'USER_DISABLED',
      'USER_NOT_FOUND',
      'USER_TOKEN_EXPIRED',
      'INVALID_GRANT',
      'MISSING_REFRESH_TOKEN',
    }.contains(message);
  }

  static Future<void> _desktopRefreshIdToken(int gen) async {
    final sdkUser = _desktopUser?._sdkUser;
    if (sdkUser != null) {
      try {
        final token = await sdkUser.getIdToken(true);
        if (gen != _desktopSessionGen) return;
        _desktopIdToken = token;
        _desktopTokenExpiry = DateTime.now().add(const Duration(hours: 1));
      } on FirebaseAuthException catch (e) {
        debugPrint('[Auth] token refresh failed: ${e.code}');
        if (const {
          'user-token-expired',
          'user-disabled',
          'user-not-found',
          'invalid-user-token',
        }.contains(e.code)) {
          await _clearDesktopSession(gen);
          await _signOutWindowsSdkQuietly();
        }
      } catch (e) {
        debugPrint('[Auth] token refresh failed: $e');
      }
      return;
    }

    final refreshToken = _desktopRefreshToken;
    if (refreshToken == null) return;
    try {
      final res = await _httpPost(
        Uri.parse(
          'https://securetoken.googleapis.com/v1/token?key=$_desktopApiKey',
        ),
        headers: {'Content-Type': 'application/x-www-form-urlencoded'},
        body:
            'grant_type=refresh_token&refresh_token=${Uri.encodeComponent(refreshToken)}',
      ).timeout(const Duration(seconds: 15));
      if (gen != _desktopSessionGen) return;
      final body = _jsonObject(res.body);
      if (res.statusCode == 200 && body != null && body['id_token'] is String) {
        _desktopIdToken = body['id_token'] as String;
        _desktopRefreshToken =
            body['refresh_token'] as String? ?? _desktopRefreshToken;
        final expiresIn =
            int.tryParse(body['expires_in']?.toString() ?? '') ?? 3600;
        _desktopTokenExpiry = DateTime.now().add(Duration(seconds: expiresIn));
        await _persistDesktopSession(gen);
      } else if (_isPermanentRefreshRejection(res.statusCode, body)) {
        debugPrint('[Auth] refresh token rejected: ${res.statusCode}');
        await _clearDesktopSession(gen);
        await _signOutWindowsSdkQuietly();
      } else {
        debugPrint('[Auth] token refresh failed: ${res.statusCode}');
      }
    } catch (e) {
      debugPrint('[Auth] token refresh failed: $e');
    }
  }

  static Future<void> _desktopDeleteAccount() async {
    final gen = _desktopSessionGen;
    final token = _desktopIdToken;
    if (token == null) return;
    Object? failure;
    try {
      final res = await _httpPost(
        Uri.parse(
          'https://identitytoolkit.googleapis.com/v1/accounts:delete?key=$_desktopApiKey',
        ),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'idToken': token}),
      ).timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) {
        failure = FirebaseAuthException(code: 'account-delete-failed');
      }
    } catch (e) {
      failure = e;
    }
    await _clearDesktopSession(gen);
    await _signOutWindowsSdkQuietly();
    if (failure != null) throw failure;
  }

  static FirebaseAuthException _mapRestError(
    String message, {
    required bool signUp,
  }) {
    if (signUp) {
      if (message == 'EMAIL_EXISTS') {
        return FirebaseAuthException(code: 'email-already-in-use');
      }
      if (message.startsWith('WEAK_PASSWORD')) {
        return FirebaseAuthException(code: 'weak-password');
      }
      if (message == 'INVALID_EMAIL') {
        return FirebaseAuthException(code: 'invalid-email');
      }
      return FirebaseAuthException(code: 'unknown', message: message);
    }
    return switch (message) {
      'EMAIL_NOT_FOUND' ||
      'INVALID_PASSWORD' ||
      'INVALID_LOGIN_CREDENTIALS' ||
      'USER_NOT_FOUND' => FirebaseAuthException(code: 'invalid-credential'),
      'USER_DISABLED' => FirebaseAuthException(code: 'user-disabled'),
      'TOO_MANY_ATTEMPTS_TRY_LATER' => FirebaseAuthException(
        code: 'too-many-requests',
      ),
      'INVALID_EMAIL' => FirebaseAuthException(code: 'invalid-email'),
      _ => FirebaseAuthException(code: 'unknown', message: message),
    };
  }
}
