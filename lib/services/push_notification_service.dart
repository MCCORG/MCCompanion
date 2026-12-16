import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'auth_service.dart';
import 'user_service.dart';

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {}

class PushNotificationService {
  PushNotificationService._();

  static FirebaseMessaging get _fcm => FirebaseMessaging.instance;
  static Future<bool>? _pushSupportFuture;

  static Future<bool> _supportsPushNotifications() async {
    final future = _pushSupportFuture ??= _detectPushSupport();
    final supported = await future;
    if (!supported && identical(_pushSupportFuture, future)) {
      _pushSupportFuture = null;
    }
    return supported;
  }

  static Future<bool> _detectPushSupport() async {
    if (Platform.isWindows || Platform.isLinux) return false;
    if (!Platform.isAndroid) return true;
    try {
      return await AuthService.areGooglePlayServicesAvailable();
    } catch (error) {
      debugPrint('[FCM] Could not check Google Play Services: $error');
      return false;
    }
  }

  static bool _initialized = false;
  static Future<bool>? _initializationFuture;
  static void Function(RemoteMessage message)? _onTap;
  static RemoteMessage? _pendingTap;
  static void Function(RemoteMessage message)? onForegroundMessage;
  static StreamSubscription<String>? _registeredSub;
  static String? _fid;
  static const _kLegacyTokenMigrated = 'fcm_legacy_token_migrated';
  static StreamSubscription<RemoteMessage>? _messageOpenedSub;
  static StreamSubscription<RemoteMessage>? _foregroundSub;
  static StreamSubscription<RemoteMessage>? _foregroundHookSub;

  static final _localNotifications = FlutterLocalNotificationsPlugin();
  static const _androidChannel = AndroidNotificationChannel(
    'mccompanion_default',
    'MCCompanion',
    description: 'General MCCompanion notifications',
    importance: Importance.high,
  );

  static Future<void> init({
    void Function(RemoteMessage message)? onNotificationTap,
  }) async {
    _onTap = onNotificationTap;
    final pending = _pendingTap;
    if (pending != null && onNotificationTap != null) {
      _pendingTap = null;
      onNotificationTap(pending);
    }
    try {
      await _ensureInitialized();
    } catch (error) {
      debugPrint('[FCM] Push initialization failed: $error');
      await _cancelSubscriptions();
      _initialized = false;
    }
  }

  static Future<bool> _ensureInitialized() {
    if (_initialized) return Future.value(true);
    return _initializationFuture ??= _initialize().whenComplete(() {
      _initializationFuture = null;
    });
  }

  static Future<bool> _initialize() async {
    try {
      if (!await _supportsPushNotifications()) return false;

      FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

      try {
        final settings = await _fcm.requestPermission(
          alert: true,
          badge: true,
          sound: true,
        );
        debugPrint('[FCM] Permission status: ${settings.authorizationStatus}');
      } catch (e) {
        debugPrint('[FCM] requestPermission error: $e');
      }

      if (Platform.isIOS) {
        await _fcm.setForegroundNotificationPresentationOptions(
          alert: true,
          badge: true,
          sound: true,
        );
      }

      if (Platform.isAndroid) {
        await _localNotifications.initialize(
          settings: const InitializationSettings(
            android: AndroidInitializationSettings('@drawable/ic_notification'),
          ),
          onDidReceiveNotificationResponse: (details) {
            _handleLocalTap(details.payload);
          },
        );

        await _localNotifications
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.createNotificationChannel(_androidChannel);

        _foregroundSub = FirebaseMessaging.onMessage.listen((message) {
          final notification = message.notification;
          final android = message.notification?.android;
          if (notification != null && android != null) {
            _localNotifications.show(
              id:
                  (message.messageId ?? notification.hashCode.toString())
                      .hashCode &
                  0x7fffffff,
              title: notification.title,
              body: notification.body,
              notificationDetails: NotificationDetails(
                android: AndroidNotificationDetails(
                  _androidChannel.id,
                  _androidChannel.name,
                  channelDescription: _androidChannel.description,
                  importance: Importance.high,
                  priority: Priority.high,
                  icon: '@drawable/ic_notification',
                ),
              ),
              payload: message.data['url'] ?? jsonEncode(message.data),
            );
          }
        });
      }

      _foregroundHookSub = FirebaseMessaging.onMessage.listen((message) {
        onForegroundMessage?.call(message);
      });

      _registeredSub = _fcm.onRegistered.listen((fid) {
        final previous = _fid;
        _fid = fid;
        if (previous != null && previous != fid) {
          unawaited(UserService.unregisterPushFid(previous));
        }
        unawaited(_sendFid(fid));
      });

      _messageOpenedSub = FirebaseMessaging.onMessageOpenedApp.listen(
        _deliverTap,
      );

      final initial = await _fcm.getInitialMessage();
      if (initial != null) _deliverTap(initial);

      if (Platform.isAndroid) {
        final launch = await _localNotifications
            .getNotificationAppLaunchDetails();
        if (launch?.didNotificationLaunchApp ?? false) {
          _handleLocalTap(launch!.notificationResponse?.payload);
        }
      }

      _initialized = true;
      return true;
    } catch (error) {
      debugPrint('[FCM] Push initialization failed: $error');
      await _cancelSubscriptions();
      _initialized = false;
      return false;
    }
  }

  static void detachTapHandler(void Function(RemoteMessage message) handler) {
    if (_onTap == handler) _onTap = null;
  }

  static void _deliverTap(RemoteMessage message) {
    final handler = _onTap;
    if (handler == null) {
      _pendingTap = message;
      return;
    }
    handler(message);
  }

  static void _handleLocalTap(String? payload) {
    if (payload == null || payload.isEmpty) return;
    if (payload.startsWith('https://')) {
      unawaited(openLink(payload));
      return;
    }
    try {
      final data = jsonDecode(payload);
      if (data is Map) {
        _deliverTap(RemoteMessage(data: data.map((k, v) => MapEntry('$k', v))));
      }
    } catch (e) {
      debugPrint('[FCM] local tap payload error: $e');
    }
  }

  static Future<void> onUserSigningOut() async {
    if (!await _supportsPushNotifications()) return;
    try {
      final fid = _fid;
      if (fid != null) await UserService.unregisterPushFid(fid);
    } catch (e) {
      debugPrint('[FCM] unregister on sign out error: $e');
    }
  }

  static Future<void> openLink(Object? url) async {
    final link = url?.toString() ?? '';
    if (!link.startsWith('https://mccompanion.net/')) return;
    try {
      await launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('[FCM] openLink error: $e');
    }
  }

  static Future<void> dispose() async {
    await _cancelSubscriptions();
    _initialized = false;
    _pushSupportFuture = null;
  }

  static Future<void> _cancelSubscriptions() async {
    await _registeredSub?.cancel();
    await _messageOpenedSub?.cancel();
    await _foregroundSub?.cancel();
    await _foregroundHookSub?.cancel();
    _foregroundHookSub = null;
    _registeredSub = null;
    _messageOpenedSub = null;
    _foregroundSub = null;
  }

  static Future<void> _registerToken() async {
    try {
      if (Platform.isIOS) {
        String? apns;
        for (int i = 0; i < 10; i++) {
          apns = await _fcm.getAPNSToken();
          if (apns != null) break;
          await Future.delayed(const Duration(seconds: 1));
        }
        if (apns == null) {
          return;
        }
      }

      final fid = _fid;
      if (fid != null) {
        await _sendFid(fid);
      } else {
        await _fcm.register();
      }
    } catch (e) {
      debugPrint('[FCM] registerToken error: $e');
    }
  }

  static Future<void> _sendFid(String fid) async {
    if (AuthService.currentUser == null) return;
    final prefs = await SharedPreferences.getInstance();
    String? legacy;
    if (prefs.getBool(_kLegacyTokenMigrated) != true) {
      try {
        legacy = await _fcm.getToken();
      } catch (e) {
        debugPrint('[FCM] legacy token lookup failed: $e');
      }
    }
    final ok = await UserService.registerPushFid(fid, replacesToken: legacy);
    if (ok) await prefs.setBool(_kLegacyTokenMigrated, true);
  }

  static Future<void> onUserSignedIn() async {
    try {
      if (!await _ensureInitialized()) return;
      await _registerToken();
    } catch (error) {
      debugPrint('[FCM] Push setup failed after sign-in: $error');
    }
  }
}
