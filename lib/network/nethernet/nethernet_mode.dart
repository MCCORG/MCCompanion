import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../util/logger.dart';
import '../broadcast_manager.dart';
import 'lan_pipe.dart';
import 'nethernet_phase.dart';

class NetherNetModeResult {
  final bool started;
  final ConnectionError? failure;

  const NetherNetModeResult.started() : started = true, failure = null;
  const NetherNetModeResult.failed(ConnectionError this.failure)
    : started = false;
}

class NetherNetMode {
  final Logger logger;
  LanPipe? _pipe;

  final List<String> events = [];
  void Function()? onUpdate;
  void Function()? onLocalNetworkBlocked;

  final ValueNotifier<bool> clientSeen = ValueNotifier(false);
  final ValueNotifier<NetherNetPhase> phase = ValueNotifier(
    NetherNetPhase.waiting,
  );

  NetherNetMode({required this.logger});

  bool get running => _pipe?.running ?? false;

  Future<NetherNetModeResult> start({
    required String serverName,
    required String remoteHost,
    required int remotePort,
    required String relayHost,
    int relayPort = 8787,
    String? fallbackRelayHost,
    void Function()? onFallbackUsed,
    int playerCount = 0,
    int maxPlayerCount = 20,
    String? resourcePackUrl,
  }) async {
    await stop();
    clientSeen.value = false;
    phase.value = NetherNetPhase.waiting;

    Future<(LanPipe, LanPipeStart)> open(String host) async {
      final pipe = LanPipe(
        logger: logger,
        relayHost: host,
        relayPort: relayPort,
      );
      pipe.onLocalNetworkBlocked = () => onLocalNetworkBlocked?.call();
      pipe.onPhase = _onPhase;
      pipe.onClosed = () {
        _pipe = null;
        phase.value = NetherNetPhase.failed;
        _log('Relay closed this session');
      };
      final outcome = await pipe.start(
        host: remoteHost,
        port: remotePort,
        serverName: serverName,
        players: playerCount,
        maxPlayers: maxPlayerCount,
        resourcePackUrl: resourcePackUrl,
      );
      return (pipe, outcome);
    }

    var (pipe, outcome) = await open(relayHost);
    final unavailable =
        outcome == LanPipeStart.relayUnreachable ||
        outcome == LanPipeStart.unsupported;
    if (unavailable && fallbackRelayHost != null) {
      _log('Relay could not be reached, trying the other one');
      (pipe, outcome) = await open(fallbackRelayHost);
      if (outcome == LanPipeStart.started) onFallbackUsed?.call();
    }

    switch (outcome) {
      case LanPipeStart.started:
        _pipe = pipe;
        _log('Broadcasting as "$serverName"');
        return const NetherNetModeResult.started();
      case LanPipeStart.refused:
        _log('Relay refused this session');
        return NetherNetModeResult.failed(
          ConnectionError.blocked(reason: pipe.refusedReason),
        );
      case LanPipeStart.portBusy:
        _log('Could not bind port 7551. Is something already using it?');
        return NetherNetModeResult.failed(ConnectionError.localPortBusy());
      case LanPipeStart.unsupported:
      case LanPipeStart.relayUnreachable:
        _log('Relay could not be reached');
        return NetherNetModeResult.failed(ConnectionError.unreachable());
    }
  }

  void _onPhase(int value) {
    switch (value) {
      case 1:
        clientSeen.value = true;
        if (phase.value == NetherNetPhase.waiting) {
          phase.value = NetherNetPhase.consoleFound;
        }
        _log('Client found');
      case 2:
        phase.value = NetherNetPhase.connecting;
      case 3:
        phase.value = NetherNetPhase.connected;
        _log('Client handed over to the relay');
      case 4:
        phase.value = NetherNetPhase.failed;
        _log('Relay could not connect the client');
    }
  }

  Future<void> stop() async {
    await _pipe?.stop();
    _pipe = null;
    clientSeen.value = false;
    phase.value = NetherNetPhase.waiting;
  }

  void _log(String message) {
    final stamp = DateTime.now().toIso8601String().substring(11, 19);
    events.insert(0, '$stamp  $message');
    if (events.length > 50) events.removeLast();
    logger.info('[NetherNet] $message');
    onUpdate?.call();
  }
}
