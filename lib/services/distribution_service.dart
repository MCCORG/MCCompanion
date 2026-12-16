import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:package_info_plus/package_info_plus.dart';

enum Distribution { standalone, store }

class DistributionService {
  static const String _override = String.fromEnvironment('DISTRIBUTION');
  static const String _storeOverride = String.fromEnvironment('STORE');
  static const String appGalleryAppId = String.fromEnvironment(
    'APPGALLERY_APP_ID',
  );

  static const String _playStorePackage = 'com.android.vending';
  static const String _appGalleryPackage = 'com.huawei.appmarket';
  static const MethodChannel _androidEnvChannel = MethodChannel(
    'net.netherdev.netherLink/android_env',
  );

  static Distribution _current = Distribution.store;
  static String _version = '';
  static String _packageName = 'net.netherdev.netherLink';
  static bool _hasGooglePlayServices = true;
  static bool _isAppGallery = _storeOverride.toLowerCase() == 'huawei';

  static Distribution get current => _current;
  static bool get isStandalone => _current == Distribution.standalone;
  static String get version => _version;
  static String get packageName => _packageName;
  static bool get hasGooglePlayServices => _hasGooglePlayServices;
  static bool get isAppGallery => _isAppGallery;

  static Future<void> init() async {
    try {
      final info = await PackageInfo.fromPlatform();
      _version = info.version;
      if (info.packageName.isNotEmpty) _packageName = info.packageName;
      _current = await _detect(info);
    } catch (_) {}
  }

  static Future<Distribution> _detect(PackageInfo info) async {
    if (Platform.isAndroid) {
      final env = await _queryAndroidEnvironment();
      final resolved = resolveAndroidEnvironment(
        installerStore: info.installerStore,
        hasGooglePlayServices: env.hasGooglePlayServices,
        hasAppGallery: env.hasAppGallery,
        distributionOverride: _override,
        storeOverride: _storeOverride,
      );
      _hasGooglePlayServices = resolved.hasGooglePlayServices;
      _isAppGallery = resolved.isAppGallery;
      return resolved.distribution;
    }

    if (_override == 'store') return Distribution.store;
    if (_override == 'standalone') return Distribution.standalone;

    if (Platform.isWindows) {
      final path = Platform.resolvedExecutable.toLowerCase();
      return path.contains(r'\windowsapps\')
          ? Distribution.store
          : Distribution.standalone;
    }

    if (Platform.isLinux) {
      final env = Platform.environment;
      final packaged =
          (env['SNAP'] ?? '').isNotEmpty ||
          (env['FLATPAK_ID'] ?? '').isNotEmpty;
      return packaged ? Distribution.store : Distribution.standalone;
    }

    if (Platform.isMacOS) {
      final macos = File(Platform.resolvedExecutable).parent; // Contents/MacOS
      final receipt = File('${macos.parent.path}/_MASReceipt/receipt');
      return receipt.existsSync()
          ? Distribution.store
          : Distribution.standalone;
    }

    return Distribution.store;
  }

  static Future<({bool hasGooglePlayServices, bool hasAppGallery})>
  _queryAndroidEnvironment() async {
    try {
      final map = await _androidEnvChannel.invokeMapMethod<String, dynamic>(
        'getEnvironment',
      );
      return (
        hasGooglePlayServices: map?['hasGooglePlayServices'] as bool? ?? true,
        hasAppGallery: map?['hasAppGallery'] as bool? ?? false,
      );
    } catch (_) {
      return (hasGooglePlayServices: true, hasAppGallery: false);
    }
  }

  @visibleForTesting
  static ({
    Distribution distribution,
    bool isAppGallery,
    bool hasGooglePlayServices,
  })
  resolveAndroidEnvironment({
    required String? installerStore,
    required bool hasGooglePlayServices,
    required bool hasAppGallery,
    String distributionOverride = '',
    String storeOverride = '',
  }) {
    final installer = installerStore ?? '';
    final store = storeOverride.toLowerCase();
    final isAppGallery =
        store == 'huawei' ||
        installer == _appGalleryPackage ||
        (installer != _playStorePackage &&
            !hasGooglePlayServices &&
            hasAppGallery);

    final Distribution distribution;
    if (distributionOverride == 'store') {
      distribution = Distribution.store;
    } else if (distributionOverride == 'standalone') {
      distribution = Distribution.standalone;
    } else if (installer == _playStorePackage || isAppGallery) {
      distribution = Distribution.store;
    } else {
      distribution = Distribution.standalone;
    }

    return (
      distribution: distribution,
      isAppGallery: isAppGallery,
      hasGooglePlayServices: hasGooglePlayServices,
    );
  }

  @visibleForTesting
  static void setForTesting({
    Distribution? current,
    String? version,
    String? packageName,
    bool? hasGooglePlayServices,
    bool? isAppGallery,
  }) {
    if (current != null) _current = current;
    if (version != null) _version = version;
    if (packageName != null) _packageName = packageName;
    if (hasGooglePlayServices != null) {
      _hasGooglePlayServices = hasGooglePlayServices;
    }
    if (isAppGallery != null) _isAppGallery = isAppGallery;
  }

  @visibleForTesting
  static void resetForTesting() {
    _current = Distribution.store;
    _version = '';
    _packageName = 'net.netherdev.netherLink';
    _hasGooglePlayServices = true;
    _isAppGallery = _storeOverride.toLowerCase() == 'huawei';
  }
}
