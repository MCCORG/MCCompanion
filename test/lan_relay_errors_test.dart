import 'dart:io';

import 'package:MCCompanion/network/broadcast_manager.dart';
import 'package:MCCompanion/network/nethernet/nethernet_mode.dart';
import 'package:MCCompanion/util/logger.dart';
import 'package:flutter_test/flutter_test.dart';

Future<NetherNetModeResult> _startAgainst(
  int relayPort, {
  String? relayHost,
  String? fallbackRelayHost,
}) async {
  final mode = NetherNetMode(logger: Logger(logCallback: (_) {}));
  try {
    return await mode.start(
      serverName: 'test',
      remoteHost: 'play.example.net',
      remotePort: 19132,
      relayHost: relayHost ?? InternetAddress.loopbackIPv4.address,
      fallbackRelayHost: fallbackRelayHost,
      relayPort: relayPort,
    );
  } finally {
    await mode.stop();
  }
}

Future<HttpServer> _relayAnswering(int status, String body) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((request) async {
    await request.drain<void>();
    request.response
      ..statusCode = status
      ..write(body);
    await request.response.close();
  });
  return server;
}

void main() {
  group('LAN mode reports why the relay did not start a session', () {
    test('a refusal carries the reason the relay gave', () async {
      final relay = await _relayAnswering(403, '{"message":" Banned: spam "}');
      addTearDown(() => relay.close(force: true));

      final result = await _startAgainst(relay.port);

      expect(result.started, isFalse);
      expect(result.failure?.kind, ConnectionErrorKind.blocked);
      expect(result.failure?.reason, 'Banned: spam');
    });

    test('a refusal without a readable reason is still a refusal', () async {
      final relay = await _relayAnswering(403, 'Forbidden');
      addTearDown(() => relay.close(force: true));

      final result = await _startAgainst(relay.port);

      expect(result.failure?.kind, ConnectionErrorKind.blocked);
      expect(result.failure?.reason, isNull);
    });

    test('a relay that cannot be reached is reported as unreachable', () async {
      final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final closedPort = probe.port;
      await probe.close();

      final result = await _startAgainst(closedPort);

      expect(result.started, isFalse);
      expect(result.failure?.kind, ConnectionErrorKind.unreachable);
    });

    test('an unreachable relay makes it try the other one', () async {
      final other = await _relayAnswering(403, '{"message":"from the other"}');
      addTearDown(() => other.close(force: true));

      final result = await _startAgainst(
        other.port,
        relayHost: 'relay.invalid',
        fallbackRelayHost: InternetAddress.loopbackIPv4.address,
      );

      expect(result.failure?.reason, 'from the other');
    });

    test('a refusal is final and does not reach the other relay', () async {
      final relay = await _relayAnswering(403, '{"message":"Banned"}');
      addTearDown(() => relay.close(force: true));

      final result = await _startAgainst(
        relay.port,
        fallbackRelayHost: 'relay.invalid',
      );

      expect(result.failure?.kind, ConnectionErrorKind.blocked);
      expect(result.failure?.reason, 'Banned');
    });
  });
}
