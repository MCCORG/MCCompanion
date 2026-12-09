import 'dart:convert';
import 'package:flutter/widgets.dart';
import '../l10n/app_localizations.dart';
import '../util/app_files.dart';

final ValueNotifier<Locale?> appLocale = ValueNotifier<Locale?>(null);

const String _fileName = 'locale.json';

Future<void> loadSavedLocale() async {
  try {
    final contents = await AppFiles.read(_fileName);
    if (contents == null) return;

    final Map<String, dynamic> decoded = jsonDecode(contents);
    final String? languageCode = decoded['languageCode'];
    if (languageCode != null && languageCode.isNotEmpty) {
      final supported = AppLocalizations.supportedLocales.any(
        (l) => l.languageCode == languageCode,
      );
      if (supported) {
        appLocale.value = Locale(languageCode);
      } else {
        appLocale.value = const Locale('en');
      }
    }
  } catch (e) {
    return;
  }
}

Future<void> setLocale(Locale locale) async {
  appLocale.value = locale;
  try {
    await AppFiles.write(
      _fileName,
      jsonEncode({'languageCode': locale.languageCode}),
    );
  } catch (_) {}
}
