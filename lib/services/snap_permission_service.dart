import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef SnapProcessRunner = Future<ProcessResult> Function(
  String executable,
  List<String> arguments,
);

class SnapPermissionService {
  static const String interfaceName = 'network-manager';
  static const String defaultSnapName = 'mccompanion';
  static const String _dismissedKey = 'snap:network_manager_prompt_dismissed';
  static const Duration _timeout = Duration(seconds: 3);
  static final RegExp _validSnapName = RegExp(r'^[a-z0-9][a-z0-9_-]*$');

  static bool isSnapEnvironment({
    bool? isLinux,
    Map<String, String>? environment,
  }) {
    final linux = isLinux ?? (!kIsWeb && Platform.isLinux);
    if (!linux) return false;
    final env = environment ?? Platform.environment;
    return (env['SNAP'] ?? '').isNotEmpty;
  }

  static String connectCommandFor({Map<String, String>? environment}) {
    final env = environment ?? (kIsWeb ? const {} : Platform.environment);
    final raw = (env['SNAP_INSTANCE_NAME'] ?? env['SNAP_NAME'] ?? '').trim();
    final snapName = _validSnapName.hasMatch(raw) ? raw : defaultSnapName;
    return 'sudo snap connect $snapName:$interfaceName';
  }

  static Future<bool> isNetworkManagerConnected({
    bool? isLinux,
    Map<String, String>? environment,
    SnapProcessRunner? processRunner,
  }) async {
    if (!isSnapEnvironment(isLinux: isLinux, environment: environment)) {
      return true;
    }

    final runner = processRunner ?? Process.run;
    try {
      final result = await runner('snapctl', const [
        'is-connected',
        interfaceName,
      ]).timeout(_timeout);
      if (result.exitCode == 0) return true;
      final stderr = (result.stderr ?? '').toString().trim();
      // `snapctl is-connected` exits with status 1 and empty stderr when the
      // plug is valid but disconnected. Any non-empty stderr signals an error
      // (missing context, unknown plug, snapd error), so fail open.
      if (result.exitCode == 1 && stderr.isEmpty) return false;
      return true;
    } catch (_) {
      return true;
    }
  }

  static Future<bool> shouldShowNetworkManagerPrompt({
    bool? isLinux,
    Map<String, String>? environment,
    SnapProcessRunner? processRunner,
  }) async {
    if (!isSnapEnvironment(isLinux: isLinux, environment: environment)) {
      return false;
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_dismissedKey) ?? false) {
        return false;
      }
    } catch (_) {}

    final connected = await isNetworkManagerConnected(
      isLinux: isLinux,
      environment: environment,
      processRunner: processRunner,
    );
    return !connected;
  }

  static Future<void> dismissNetworkManagerPrompt() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_dismissedKey, true);
    } catch (_) {}
  }
}
