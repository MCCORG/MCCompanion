import 'package:MCCompanion/services/distribution_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(DistributionService.resetForTesting);

  group('DistributionService.resolveAndroidEnvironment', () {
    test('Google Play install on a GMS device stays Play Store', () {
      final env = DistributionService.resolveAndroidEnvironment(
        installerStore: 'com.android.vending',
        hasGooglePlayServices: true,
        hasAppGallery: false,
      );

      expect(env.distribution, Distribution.store);
      expect(env.isAppGallery, isFalse);
      expect(env.hasGooglePlayServices, isTrue);
    });

    test(
      'Huawei AppGallery install on HMS-only phone is detected as store',
      () {
        final env = DistributionService.resolveAndroidEnvironment(
          installerStore: 'com.huawei.appmarket',
          hasGooglePlayServices: false,
          hasAppGallery: true,
        );

        expect(env.distribution, Distribution.store);
        expect(env.isAppGallery, isTrue);
        expect(env.hasGooglePlayServices, isFalse);
      },
    );

    test(
      'Huawei AppGallery install on a GMS+HMS phone uses AppGallery mode',
      () {
        final env = DistributionService.resolveAndroidEnvironment(
          installerStore: 'com.huawei.appmarket',
          hasGooglePlayServices: true,
          hasAppGallery: true,
        );

        expect(env.distribution, Distribution.store);
        expect(env.isAppGallery, isTrue);
        expect(env.hasGooglePlayServices, isTrue);
      },
    );

    test(
      'Sideloaded APK on an HMS-only Huawei device uses AppGallery mode',
      () {
        final env = DistributionService.resolveAndroidEnvironment(
          installerStore: null,
          hasGooglePlayServices: false,
          hasAppGallery: true,
        );

        expect(env.distribution, Distribution.store);
        expect(env.isAppGallery, isTrue);
        expect(env.hasGooglePlayServices, isFalse);
      },
    );

    test('Sideloaded APK on a standard GMS Android phone stays standalone', () {
      final env = DistributionService.resolveAndroidEnvironment(
        installerStore: null,
        hasGooglePlayServices: true,
        hasAppGallery: false,
      );

      expect(env.distribution, Distribution.standalone);
      expect(env.isAppGallery, isFalse);
      expect(env.hasGooglePlayServices, isTrue);
    });

    test('Sideloaded APK on a de-Googled device without AppGallery stays standalone', () {
      final env = DistributionService.resolveAndroidEnvironment(
        installerStore: null,
        hasGooglePlayServices: false,
        hasAppGallery: false,
      );

      expect(env.distribution, Distribution.standalone);
      expect(env.isAppGallery, isFalse);
      expect(env.hasGooglePlayServices, isFalse);
    });

    test('Google Play installer is never misclassified as AppGallery', () {
      final env = DistributionService.resolveAndroidEnvironment(
        installerStore: 'com.android.vending',
        hasGooglePlayServices: false,
        hasAppGallery: true,
      );

      expect(env.distribution, Distribution.store);
      expect(env.isAppGallery, isFalse);
    });

    test('STORE=huawei dart-define forces AppGallery store mode', () {
      final env = DistributionService.resolveAndroidEnvironment(
        installerStore: null,
        hasGooglePlayServices: true,
        hasAppGallery: false,
        storeOverride: 'HUAWEI',
      );

      expect(env.distribution, Distribution.store);
      expect(env.isAppGallery, isTrue);
    });

    test('Explicit DISTRIBUTION overrides take precedence', () {
      final forcedStore = DistributionService.resolveAndroidEnvironment(
        installerStore: null,
        hasGooglePlayServices: true,
        hasAppGallery: false,
        distributionOverride: 'store',
      );
      expect(forcedStore.distribution, Distribution.store);
      expect(forcedStore.isAppGallery, isFalse);

      final forcedStandalone = DistributionService.resolveAndroidEnvironment(
        installerStore: 'com.huawei.appmarket',
        hasGooglePlayServices: false,
        hasAppGallery: true,
        distributionOverride: 'standalone',
      );
      expect(forcedStandalone.distribution, Distribution.standalone);
      expect(forcedStandalone.isAppGallery, isTrue);
    });
  });

  test('setForTesting and resetForTesting update static getters', () {
    DistributionService.setForTesting(
      current: Distribution.standalone,
      version: '5.2.3',
      packageName: 'net.netherdev.netherLink',
      hasGooglePlayServices: false,
      isAppGallery: true,
    );

    expect(DistributionService.isStandalone, isTrue);
    expect(DistributionService.version, '5.2.3');
    expect(DistributionService.packageName, 'net.netherdev.netherLink');
    expect(DistributionService.hasGooglePlayServices, isFalse);
    expect(DistributionService.isAppGallery, isTrue);

    DistributionService.resetForTesting();

    expect(DistributionService.isStandalone, isFalse);
    expect(DistributionService.hasGooglePlayServices, isTrue);
    expect(DistributionService.isAppGallery, isFalse);
  });
}
