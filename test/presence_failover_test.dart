import 'package:MCCompanion/constants/app_constants.dart';
import 'package:MCCompanion/services/presence_service.dart';
import 'package:MCCompanion/services/region_detector.dart';
import 'package:MCCompanion/services/relay_service.dart';
import 'package:flutter_test/flutter_test.dart';

String _ws(Map<String, String> relay) =>
    relay['base']!.replaceFirst('https://', 'wss://');

void main() {
  final relays = AppConstants.relayServers;

  tearDown(() => RelayService.selection.value = null);

  for (final preferred in relays) {
    final other = relays.firstWhere((r) => r['ip'] != preferred['ip']);

    test('presence fails over from ${preferred['name']} to '
        '${other['name']} over wss', () {
      RelayService.setRelay(
        RelaySelection.fromIp(preferred['ip'], RelaySource.geo)!,
      );

      final attempts = [
        for (var failures = 0; failures < 8; failures++)
          PresenceService.wsBaseAfterFailures(failures),
      ];

      expect(attempts, [
        _ws(preferred),
        _ws(preferred),
        _ws(other),
        _ws(other),
        _ws(preferred),
        _ws(preferred),
        _ws(other),
        _ws(other),
      ]);
      for (final url in attempts) {
        expect(Uri.parse(url).scheme, 'wss', reason: url);
      }
    });
  }
}
