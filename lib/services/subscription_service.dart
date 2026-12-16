import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:http/http.dart' as http;

import '../constants/app_constants.dart';
import '../models/subscription_model.dart';
import 'auth_service.dart';
import 'distribution_service.dart';

class SubscriptionService extends ChangeNotifier {
  static final SubscriptionService instance = SubscriptionService._();
  SubscriptionService._();
  static bool get supportsSubscriptions =>
      Platform.isIOS ||
      Platform.isMacOS ||
      (Platform.isAndroid &&
          DistributionService.hasGooglePlayServices &&
          !DistributionService.isAppGallery);

  static const String _base = AppConstants.apiBase;
  static const Duration _timeout = Duration(seconds: 10);

  static const String _rcAppleKey = 'appl_AAUDAAXgqNuMxqNzplqLdBHpxKr';
  static const String _rcGoogleKey = 'goog_pUxzsaywbuAhIrRYuLsunoHBVZl';

  SubscriptionStatus _status = SubscriptionStatus.free;
  bool _initialized = false;
  bool _loading = false;

  bool _purchasesConfigured = false;
  String? _purchasesUid;
  String? _desiredUid;
  int _accountGen = 0;
  Future<void> _identityOp = Future<void>.value();

  SubscriptionStatus get status => _status;
  bool get loading => _loading;
  bool get isPro => _status.active;

  Future<void> init(String firebaseUid) async {
    if (!supportsSubscriptions) {
      _initialized = true;
      _status = SubscriptionStatus.free;
      return;
    }
    final accountChanged = _desiredUid != firebaseUid;
    if (accountChanged) {
      _accountGen++;
      _desiredUid = firebaseUid;
      _status = SubscriptionStatus.free;
      _loading = false;
      notifyListeners();
    }
    if (_initialized && !accountChanged && _purchasesUid == firebaseUid) return;
    _initialized = true;

    final gen = _accountGen;
    await _syncPurchasesIdentity();
    if (gen == _accountGen && _desiredUid == firebaseUid) {
      await refreshStatus();
    }
  }

  bool get _identityInSync =>
      _desiredUid != null &&
      _purchasesConfigured &&
      _purchasesUid == _desiredUid;

  Future<bool> _identityReady() async {
    await _identityOp;
    if (_identityInSync || _desiredUid == null) return _identityInSync;
    await _syncPurchasesIdentity();
    if (_identityInSync) unawaited(refreshStatus());
    return _identityInSync;
  }

  Future<void> _syncPurchasesIdentity() {
    final op = _identityOp.then((_) async {
      while (true) {
        final target = _desiredUid;
        if (target == null) {
          if (_purchasesConfigured && _purchasesUid != null) {
            try {
              await Purchases.logOut();
            } catch (e) {
              debugPrint('[SubscriptionService] logOut error: $e');
            }
            _purchasesUid = null;
          }
          if (_desiredUid == null) return;
          continue;
        }
        if (!_purchasesConfigured) {
          try {
            await Purchases.setLogLevel(LogLevel.warn);

            final config = PurchasesConfiguration(
              Platform.isIOS || Platform.isMacOS ? _rcAppleKey : _rcGoogleKey,
            )..appUserID = target;

            await Purchases.configure(config);
            _purchasesConfigured = true;
            _purchasesUid = target;

            Purchases.addCustomerInfoUpdateListener((_) => refreshStatus());
          } catch (e) {
            debugPrint('[SubscriptionService] init error: $e');
            return;
          }
          continue;
        }
        if (_purchasesUid != target) {
          try {
            await Purchases.logIn(target);
            _purchasesUid = target;
          } catch (e) {
            debugPrint('[SubscriptionService] logIn error: $e');
            return;
          }
          continue;
        }
        return;
      }
    });
    _identityOp = op.catchError((_) {});
    return op;
  }

  Future<void> refreshStatus() async {
    final gen = _accountGen;
    final expectedUid = _desiredUid;
    if (expectedUid == null) {
      _status = SubscriptionStatus.free;
      _loading = false;
      notifyListeners();
      return;
    }
    try {
      _loading = true;
      notifyListeners();

      final token = await AuthService.getIdToken();
      if (gen != _accountGen || _desiredUid != expectedUid) return;
      if (token == null) {
        _status = SubscriptionStatus.free;
        return;
      }

      final res = await http
          .get(
            Uri.parse('$_base/api/users/me/subscription'),
            headers: {'Authorization': 'Bearer $token'},
          )
          .timeout(_timeout);

      if (gen != _accountGen || _desiredUid != expectedUid) return;
      if (res.statusCode == 200) {
        _status = SubscriptionStatus.fromJson(
          jsonDecode(res.body) as Map<String, dynamic>,
        );
      }
    } catch (e) {
      debugPrint('[SubscriptionService] refreshStatus error: $e');
    } finally {
      if (gen == _accountGen && _desiredUid == expectedUid) {
        _loading = false;
        notifyListeners();
      }
    }
  }

  Future<List<Package>> getPackages() async {
    if (!supportsSubscriptions) return [];
    try {
      final offerings = await Purchases.getOfferings();
      return offerings.current?.availablePackages ?? [];
    } catch (e) {
      debugPrint('[SubscriptionService] getPackages error: $e');
      return [];
    }
  }

  Future<({bool success, String? error})> purchase(Package package) async {
    if (!supportsSubscriptions) {
      return (success: false, error: 'unsupported-platform');
    }
    if (!await _identityReady()) {
      return (success: false, error: 'not-signed-in');
    }
    try {
      await Purchases.purchase(PurchaseParams.package(package));
      for (int i = 0; i < 5; i++) {
        await Future.delayed(const Duration(seconds: 2));
        await refreshStatus();
        if (_status.active) break;
      }
      return (success: true, error: null);
    } on PlatformException catch (e) {
      final code = PurchasesErrorHelper.getErrorCode(e);
      if (code == PurchasesErrorCode.purchaseCancelledError) {
        return (success: false, error: 'cancelled');
      }
      return (success: false, error: e.message ?? code.toString());
    } catch (e) {
      return (success: false, error: e.toString());
    }
  }

  Future<({bool success, String? error})> restorePurchases() async {
    if (!supportsSubscriptions) {
      return (success: false, error: 'unsupported-platform');
    }
    if (!await _identityReady()) {
      return (success: false, error: 'not-signed-in');
    }
    try {
      await Purchases.restorePurchases();
      await refreshStatus();
      return (success: true, error: null);
    } catch (e) {
      return (success: false, error: e.toString());
    }
  }

  void reset() {
    _accountGen++;
    _desiredUid = null;
    _status = SubscriptionStatus.free;
    _loading = false;
    _initialized = false;
    notifyListeners();
    if (supportsSubscriptions) {
      unawaited(_syncPurchasesIdentity());
    }
  }
}
