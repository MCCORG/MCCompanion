import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:MCCompanion/util/resource_pack_prefs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ResourcePackPrefs.saveUploadedPack', () {
    test(
      'a first upload is active even though the toggle starts off',
      () async {
        SharedPreferences.setMockInitialValues({});
        expect(await ResourcePackPrefs.isEnabled(), isFalse);

        await ResourcePackPrefs.saveUploadedPack(
          url: 'https://example.com/pack.mcpack',
          filename: 'pack.mcpack',
        );

        expect(await ResourcePackPrefs.isEnabled(), isTrue);
        expect(
          await ResourcePackPrefs.getActiveUrl(),
          'https://example.com/pack.mcpack',
        );
        expect(await ResourcePackPrefs.getFilename(), 'pack.mcpack');
        expect(await ResourcePackPrefs.isUpload(), isTrue);
      },
    );

    test('uploading after removing a pack turns it back on', () async {
      SharedPreferences.setMockInitialValues({});
      await ResourcePackPrefs.saveUploadedPack(
        url: 'https://example.com/old.mcpack',
        filename: 'old.mcpack',
      );
      await ResourcePackPrefs.clear();
      expect(await ResourcePackPrefs.getActiveUrl(), isNull);

      await ResourcePackPrefs.saveUploadedPack(
        url: 'https://example.com/new.mcpack',
        filename: 'new.mcpack',
      );

      expect(
        await ResourcePackPrefs.getActiveUrl(),
        'https://example.com/new.mcpack',
      );
    });

    test('a pack the user turned off stays off', () async {
      SharedPreferences.setMockInitialValues({});
      await ResourcePackPrefs.saveUploadedPack(
        url: 'https://example.com/pack.mcpack',
        filename: 'pack.mcpack',
      );
      await ResourcePackPrefs.setEnabled(false);

      expect(await ResourcePackPrefs.getActiveUrl(), isNull);
    });
  });
}
