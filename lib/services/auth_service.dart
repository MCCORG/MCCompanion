import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:http/http.dart' as http;

import '../constants/app_constants.dart';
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
    User? sdkUser,
    bool restEmailVerified = true,
  }) : _sdkUser = sdkUser,
       _restEmailVerified = restEmailVerified;

  /// For accounts signed in through the REST API (Windows and Linux) this
  /// comes from `accounts:lookup`, instead of always claiming "verified".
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
  static final GoogleSignIn _googleSignIn = GoogleSignIn(
    serverClientId:
        '670852401318-1g70oikt58ouipfc09re6ik60odu5vhs.apps.googleusercontent.com',
  );

  static final _desktopUserCtrl = StreamController<AuthUser?>.broadcast();
  static AuthUser? _desktopUser;
  static String? _desktopIdToken;
  static String? _desktopRefreshToken;
  static DateTime? _desktopTokenExpiry;
  static int _desktopSessionGen = 0;
  static Future<void>? _desktopRefreshInFlight;
  static int? _desktopRefreshGen;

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

  static bool get _usesDesktopAuth => Platform.isWindows || Platform.isLinux;

  static const _linuxGoogleClientId = String.fromEnvironment(
    'GOOGLE_DESKTOP_CLIENT_ID',
    defaultValue:
        '670852401318-8hcni7869tgj4fhl2oolbqnrqqhc6qop.apps.googleusercontent.com',
  );
  static const _linuxCallbackPort = 8123;

  static bool get linuxGoogleAvailable => _linuxGoogleClientId.isNotEmpty;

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
      final gen = _desktopSessionGen;
      if (_desktopIdToken != null &&
          _desktopTokenExpiry != null &&
          DateTime.now().isAfter(
            _desktopTokenExpiry!.subtract(const Duration(minutes: 5)),
          )) {
        // Share one refresh between concurrent callers in the same session
        // instead of firing a request per API call.
        final Future<void> inFlight;
        if (_desktopRefreshInFlight != null && _desktopRefreshGen == gen) {
          inFlight = _desktopRefreshInFlight!;
        } else {
          _desktopRefreshGen = gen;
          late final Future<void> created;
          created = _desktopRefreshIdToken(gen).whenComplete(() {
            if (identical(_desktopRefreshInFlight, created)) {
              _desktopRefreshInFlight = null;
              _desktopRefreshGen = null;
            }
          });
          _desktopRefreshInFlight = created;
          inFlight = created;
        }
        await inFlight;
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
    if (Platform.isLinux) return _linuxGoogleSignIn();
    if (_usesDesktopAuth) {
      final provider = GoogleAuthProvider();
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
      return;
    }
    final googleUser = await _googleSignIn.signIn();
    if (googleUser == null) return;
    final googleAuth = await googleUser.authentication;
    final credential = GoogleAuthProvider.credential(
      accessToken: googleAuth.accessToken,
      idToken: googleAuth.idToken,
    );
    await _auth.signInWithCredential(credential);
  }

  static String _randomVerifier() {
    const chars =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';
    final rnd = Random.secure();
    return List.generate(64, (_) => chars[rnd.nextInt(chars.length)]).join();
  }

  static Future<void> _linuxGoogleSignIn() async {
    if (_linuxGoogleClientId.isEmpty) {
      throw Exception('google-signin-unavailable');
    }

    final verifier = _randomVerifier();
    final state = _randomVerifier();
    final challenge = base64Url
        .encode(sha256.convert(ascii.encode(verifier)).bytes)
        .replaceAll('=', '');
    final redirectUri = 'http://localhost:$_linuxCallbackPort';

    final authUrl = Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
      'client_id': _linuxGoogleClientId,
      'redirect_uri': redirectUri,
      'response_type': 'code',
      'scope': 'openid email profile',
      'code_challenge': challenge,
      'code_challenge_method': 'S256',
      'prompt': 'select_account',
      'state': state,
    });

    final result = await FlutterWebAuth2.authenticate(
      url: authUrl.toString(),
      callbackUrlScheme: redirectUri,
      options: const FlutterWebAuth2Options(useWebview: false),
    );

    final params = Uri.parse(result).queryParameters;
    final code = params['code'];
    if (code == null) {
      if (params['error'] != null) throw Exception('google-signin-cancelled');
      return;
    }
    // The loopback port is fixed, so make sure this answer belongs to the
    // request we just started and was not injected by another local process.
    if (params['state'] != state) throw Exception('google-signin-failed');

    final res = await http
        .post(
          Uri.parse('${AppConstants.apiBase}/api/auth/desktop/google'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'code': code,
            'codeVerifier': verifier,
            'redirectUri': redirectUri,
          }),
        )
        .timeout(const Duration(seconds: 20));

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
      _beginDesktopSessionTransition();
      _desktopUserCtrl.add(null);
      return;
    }
    await _googleSignIn.signOut();
    await _auth.signOut();
  }

  static Future<void> _desktopEmailAuth(
    String email,
    String password, {
    required bool signUp,
  }) async {
    final endpoint = signUp ? 'accounts:signUp' : 'accounts:signInWithPassword';

    final res = await http
        .post(
          Uri.parse(
            'https://identitytoolkit.googleapis.com/v1/$endpoint?key=$_desktopApiKey',
          ),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'email': email,
            'password': password,
            'returnSecureToken': true,
          }),
        )
        .timeout(const Duration(seconds: 15));

    // A proxy or outage can answer with an HTML page, so never assume JSON.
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

  /// Stores a REST sign-in response (`idToken`, `refreshToken`, `localId`)
  /// and looks up whether the e-mail address is verified.
  static Future<void> _applyDesktopSession(
    Map<String, dynamic> body, {
    String? fallbackEmail,
  }) async {
    final uid = body['localId'];
    final idToken = body['idToken'];
    if (uid is! String || uid.isEmpty || idToken is! String) {
      throw FirebaseAuthException(code: 'unknown');
    }
    // Invalidate previous session credentials immediately so a concurrent
    // getIdToken() cannot refresh the old account under the new generation.
    final gen = _beginDesktopSessionTransition();
    final refreshToken = body['refreshToken'] as String?;
    final expiresIn = int.tryParse(body['expiresIn']?.toString() ?? '') ?? 3600;
    final expiry = DateTime.now().add(Duration(seconds: expiresIn));
    final verified = await _lookupEmailVerified(idToken) ?? true;
    // Ignore stale completion if sign-out or another sign-in ran while awaiting.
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
  }

  /// Asks Firebase whether the signed-in account's e-mail is verified.
  /// Returns null when that cannot be determined right now.
  static Future<bool?> _lookupEmailVerified(String idToken) async {
    try {
      final res = await http
          .post(
            Uri.parse(
              'https://identitytoolkit.googleapis.com/v1/accounts:lookup?key=$_desktopApiKey',
            ),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'idToken': idToken}),
          )
          .timeout(const Duration(seconds: 10));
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
    _desktopUser = AuthUser._(
      uid: user.uid,
      email: user.email,
      restEmailVerified: verified,
    );
  }

  static Future<void> _desktopRefreshIdToken(int gen) async {
    final sdkUser = _desktopUser?._sdkUser;
    if (sdkUser != null) {
      try {
        final token = await sdkUser.getIdToken(true);
        if (gen != _desktopSessionGen) return;
        _desktopIdToken = token;
        _desktopTokenExpiry = DateTime.now().add(const Duration(hours: 1));
      } catch (_) {}
      return;
    }

    final refreshToken = _desktopRefreshToken;
    if (refreshToken == null) return;
    try {
      final res = await http
          .post(
            Uri.parse(
              'https://securetoken.googleapis.com/v1/token?key=$_desktopApiKey',
            ),
            headers: {'Content-Type': 'application/x-www-form-urlencoded'},
            body:
                'grant_type=refresh_token&refresh_token=${Uri.encodeComponent(refreshToken)}',
          )
          .timeout(const Duration(seconds: 15));
      if (gen != _desktopSessionGen) return;
      final body = _jsonObject(res.body);
      if (res.statusCode == 200 && body != null && body['id_token'] is String) {
        _desktopIdToken = body['id_token'] as String;
        _desktopRefreshToken =
            body['refresh_token'] as String? ?? _desktopRefreshToken;
        final expiresIn =
            int.tryParse(body['expires_in']?.toString() ?? '') ?? 3600;
        _desktopTokenExpiry = DateTime.now().add(Duration(seconds: expiresIn));
      } else if (res.statusCode == 400 || res.statusCode == 401) {
        // The refresh token was revoked, the account disabled or deleted.
        // Keeping the expired session would only make every request fail
        // while the app still looks signed in, so sign out instead.
        await signOut();
      }
    } catch (_) {
      // Network trouble: keep the current token and try again next time.
    }
  }

  static Future<void> _desktopDeleteAccount() async {
    final gen = _desktopSessionGen;
    final token = _desktopIdToken;
    if (token == null) return;
    Object? failure;
    try {
      final res = await http
          .post(
            Uri.parse(
              'https://identitytoolkit.googleapis.com/v1/accounts:delete?key=$_desktopApiKey',
            ),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'idToken': token}),
          )
          .timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) {
        failure = FirebaseAuthException(code: 'account-delete-failed');
      }
    } catch (e) {
      failure = e;
    }
    if (gen == _desktopSessionGen) {
      _desktopSessionGen++;
      _desktopUser = null;
      _desktopIdToken = null;
      _desktopRefreshToken = null;
      _desktopTokenExpiry = null;
      _desktopRefreshInFlight = null;
      _desktopRefreshGen = null;
      _desktopUserCtrl.add(null);
    }
    // Report the failure instead of pretending it worked, like the SDK does.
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
