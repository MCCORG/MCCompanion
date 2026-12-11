import 'dart:io';

import 'package:MCCompanion/network/broadcast_manager.dart';
import 'package:MCCompanion/network/nethernet/nethernet_mode.dart';
import 'package:MCCompanion/util/logger.dart';
import 'package:flutter_test/flutter_test.dart';

Future<NetherNetModeResult> _startAgainst(int relayPort) async {
  final mode = NetherNetMode(logger: Logger(logCallback: (_) {}));
  try {
    return await mode.start(
      serverName: 'test',
      remoteHost: 'play.example.net',
      remotePort: 19132,
      relayHost: InternetAddress.loopbackIPv4.address,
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
  });
}
