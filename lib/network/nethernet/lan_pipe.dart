import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../util/logger.dart';
import '../route_session.dart';

enum LanPipeStart { started, unsupported, refused, relayUnreachable, portBusy }

class LanPipe {
  static const int lanPort = 7551;
  static const String _path = '/nethernet/lan';

  static const int _frameReady = 1;
  static const int _frameBroadcast = 2;
  static const int _frameSend = 3;
  static const int _framePhase = 4;

  static const int _maxCached = 64;
  static const int _maxFrame = 64 * 1024;
  static const Duration _reconnectDelay = Duration(seconds: 2);
  static const Duration _openTimeout = Duration(seconds: 8);
  static const Duration _beaconInterval = Duration(seconds: 1);
  static const int _maxConsoles = 16;

  final Logger logger;
  final String relayHost;
  final int relayPort;

  void Function(int phase)? onPhase;
  void Function()? onLocalNetworkBlocked;
  void Function()? onClosed;

  LanPipe({
    required this.logger,
    required this.relayHost,
    this.relayPort = 8787,
  });

  final HttpClient _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 8)
    ..idleTimeout = const Duration(seconds: 30);

  RawDatagramSocket? _socket;
  StreamSubscription<RawSocketEvent>? _socketSubscription;
  StreamSubscription<List<int>>? _streamSubscription;
  String? _tunnelId;
  Map<String, Object>? _hello;
  bool _stopped = true;
  bool _recovering = false;
  bool _reconnecting = false;
  Future<void> _forwarding = Future<void>.value();
  bool _blockedReported = false;
  final LinkedHashMap<String, Uint8List> _cache = LinkedHashMap();
  final BytesBuilder _buffer = BytesBuilder(copy: false);
  Uint8List? _advertisement;
  Timer? _beacon;
  final LinkedHashMap<String, InternetAddress> _consoles = LinkedHashMap();

  bool get running => _socket != null;

  String? refusedReason;

  Future<LanPipeStart> start({
    required String host,
    required int port,
    required String serverName,
    required int players,
    required int maxPlayers,
    String? resourcePackUrl,
  }) async {
    _stopped = false;
    _hello = {
      'sessionId': RouteSession.id,
      'host': host,
      'port': port,
      'name': serverName,
      'players': players,
      'maxPlayers': maxPlayers,
      'resourcePackUrl': ?resourcePackUrl,
    };

    final opened = await _open();
    if (opened != LanPipeStart.started) {
      await stop();
      return opened;
    }
    if (!await _bind()) {
      await stop();
      return LanPipeStart.portBusy;
    }
    await _primeLocalNetwork();
    return LanPipeStart.started;
  }

  Future<LanPipeStart> _open() async {
    try {
      final request = await _client
          .postUrl(
            Uri(scheme: 'http', host: relayHost, port: relayPort, path: _path),
          )
          .timeout(_openTimeout);
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(_hello));
      final response = await request.close().timeout(_openTimeout);
      if (response.statusCode == 404 || response.statusCode == 501) {
        await response.drain<void>();
        return LanPipeStart.unsupported;
      }
      if (response.statusCode == 403) {
        refusedReason = await _refusalReason(response);
        return LanPipeStart.refused;
      }
      if (response.statusCode != 200) {
        await response.drain<void>();
        logger.error('LAN pipe refused by relay (${response.statusCode})');
        return LanPipeStart.relayUnreachable;
      }
      _buffer.clear();
      final ready = Completer<bool>();
      _streamSubscription = response.listen(
        (chunk) => _onChunk(chunk, ready),
        onError: (_) => _onStreamEnd(ready),
        onDone: () => _onStreamEnd(ready),
        cancelOnError: true,
      );
      final ok = await ready.future.timeout(
        _openTimeout,
        onTimeout: () => false,
      );
      return ok ? LanPipeStart.started : LanPipeStart.relayUnreachable;
    } catch (e) {
      logger.error('LAN pipe could not reach the relay: $e');
      return LanPipeStart.relayUnreachable;
    }
  }

  static Future<String?> _refusalReason(HttpClientResponse response) async {
    try {
      final parsed = jsonDecode(
        await utf8.decodeStream(response).timeout(_openTimeout),
      );
      final message = parsed is Map ? parsed['message'] : null;
      if (message is String && message.trim().isNotEmpty) {
        return message.trim();
      }
    } catch (_) {}
    return null;
  }

  void _onStreamEnd(Completer<bool> ready) {
    if (!ready.isCompleted) ready.complete(false);
    _tunnelId = null;
    _advertisement = null;
    _streamSubscription = null;
    if (_stopped) return;
    logger.info('LAN pipe to the relay ended, reconnecting');
    unawaited(_reconnect());
  }

  Future<void> _reconnect() async {
    if (_reconnecting) return;
    _reconnecting = true;
    try {
      await _reconnectLoop();
    } finally {
      _reconnecting = false;
    }
  }

  Future<void> _reconnectLoop() async {
    while (!_stopped && _tunnelId == null) {
      await Future<void>.delayed(_reconnectDelay);
      if (_stopped) return;
      _hello = {...?_hello, 'resume': true};
      final outcome = await _open();
      if (outcome == LanPipeStart.started) {
        logger.info('LAN pipe reconnected');
        return;
      }
      if (outcome == LanPipeStart.refused ||
          outcome == LanPipeStart.unsupported) {
        logger.info('LAN pipe closed by the relay');
        await stop();
        onClosed?.call();
        return;
      }
    }
  }

  void _onChunk(List<int> chunk, Completer<bool> ready) {
    _buffer.add(chunk);
    var data = _buffer.takeBytes();
    var offset = 0;
    while (data.length - offset >= 5) {
      final view = ByteData.sublistView(data, offset);
      final kind = view.getUint8(0);
      final length = view.getUint32(1);
      if (length > _maxFrame) {
        unawaited(_streamSubscription?.cancel());
        _onStreamEnd(ready);
        return;
      }
      if (data.length - offset - 5 < length) break;
      final payload = Uint8List.sublistView(
        data,
        offset + 5,
        offset + 5 + length,
      );
      offset += 5 + length;
      _onFrame(kind, payload, ready);
    }
    if (offset < data.length) _buffer.add(Uint8List.sublistView(data, offset));
  }

  void _onFrame(int kind, Uint8List payload, Completer<bool> ready) {
    switch (kind) {
      case _frameReady:
        _tunnelId = utf8.decode(payload);
        _cache.clear();
        _advertisement = null;
        if (!ready.isCompleted) ready.complete(true);
      case _frameBroadcast:
        final advertisement = Uint8List.fromList(payload);
        _advertisement = advertisement;
        unawaited(_broadcast(advertisement));
        _beacon ??= Timer.periodic(_beaconInterval, (_) => _beat());
      case _frameSend:
        _onSend(payload);
      case _framePhase:
        if (payload.isNotEmpty) onPhase?.call(payload[0]);
    }
  }

  void _beat() {
    final advertisement = _advertisement;
    if (_stopped || advertisement == null) return;
    unawaited(_broadcast(advertisement));
    for (final console in _consoles.values) {
      _send(advertisement, console, lanPort, quiet: true);
    }
  }

  void _rememberConsole(InternetAddress address, Uint8List raw) {
    if (!_isUnicast(address)) return;
    final advertisement = _advertisement;
    if (advertisement != null && _sameBytes(raw, advertisement)) return;
    final key = address.address;
    _consoles.remove(key);
    _consoles[key] = address;
    while (_consoles.length > _maxConsoles) {
      _consoles.remove(_consoles.keys.first);
    }
  }

  static bool _isUnicast(InternetAddress address) {
    if (address.type != InternetAddressType.IPv4) return false;
    final o = address.rawAddress;
    if (o[0] == 0 || o[0] == 127 || o[0] >= 224) return false;
    return o[3] != 0 && o[3] != 255;
  }

  static bool _sameBytes(Uint8List a, Uint8List b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void _onSend(Uint8List payload) {
    final view = ByteData.sublistView(payload);
    final addressLength = view.getUint8(0);
    if (addressLength != 4 && addressLength != 16) return;
    var offset = 1;
    final address = InternetAddress.fromRawAddress(
      Uint8List.fromList(payload.sublist(offset, offset + addressLength)),
    );
    offset += addressLength;
    final port = view.getUint16(offset);
    offset += 2;
    final keyLength = view.getUint16(offset);
    offset += 2;
    final key = keyLength == 0
        ? null
        : base64.encode(payload.sublist(offset, offset + keyLength));
    offset += keyLength;
    final datagram = Uint8List.fromList(payload.sublist(offset));
    if (key != null) {
      _cache.remove(key);
      _cache[key] = datagram;
      while (_cache.length > _maxCached) {
        _cache.remove(_cache.keys.first);
      }
    }
    _send(datagram, address, port);
  }

  Future<bool> _bind() async {
    try {
      final socket = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        lanPort,
        reuseAddress: true,
        reusePort: Platform.isIOS || Platform.isMacOS,
      );
      socket.broadcastEnabled = true;
      _socket = socket;
      if (!_recovering) _blockedReported = false;
      _socketSubscription = socket.listen(
        _onDatagramEvent,
        onError: (Object e) {
          if (_isLocalNetworkBlocked(e)) {
            _reportBlocked(e);
          } else {
            logger.error('LAN socket error: $e');
          }
          unawaited(_recoverSocket());
        },
        onDone: () => unawaited(_recoverSocket()),
      );
      return true;
    } catch (e) {
      logger.error('LAN socket could not bind: $e');
      return false;
    }
  }

  Future<void> _recoverSocket() async {
    if (_stopped || _recovering) return;
    _recovering = true;
    try {
      await _socketSubscription?.cancel();
      _socketSubscription = null;
      _socket?.close();
      _socket = null;
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (!_stopped) await _bind();
    } finally {
      _recovering = false;
    }
  }

  void _onDatagramEvent(RawSocketEvent event) {
    if (event != RawSocketEvent.read) return;
    final datagram = _socket?.receive();
    if (datagram == null) return;
    final raw = Uint8List.fromList(datagram.data);
    _rememberConsole(datagram.address, raw);

    final cached = _cache[base64.encode(raw)];
    if (cached != null) {
      _send(cached, datagram.address, datagram.port);
      return;
    }

    final id = _tunnelId;
    if (id == null) return;
    final address = datagram.address;
    final port = datagram.port;
    _forwarding = _forwarding.then(
      (_) => _forward(
        id,
        address,
        port,
        raw,
      ).timeout(const Duration(seconds: 3), onTimeout: () {}),
    );
  }

  Future<void> _forward(
    String id,
    InternetAddress address,
    int port,
    Uint8List raw,
  ) async {
    final addressBytes = address.rawAddress;
    final body = BytesBuilder(copy: false)
      ..addByte(addressBytes.length)
      ..add(addressBytes)
      ..add([port >> 8 & 0xff, port & 0xff])
      ..add(raw);
    try {
      final request = await _client.postUrl(
        Uri(
          scheme: 'http',
          host: relayHost,
          port: relayPort,
          path: '$_path/$id',
        ),
      );
      request.headers.contentType = ContentType.binary;
      request.add(body.takeBytes());
      final response = await request.close();
      await response.drain<void>();
    } catch (_) {}
  }

  bool _send(
    Uint8List datagram,
    InternetAddress address,
    int port, {
    bool quiet = false,
  }) {
    final socket = _socket;
    if (socket == null) return false;
    try {
      return socket.send(datagram, address, port) > 0;
    } catch (e) {
      if (quiet) return false;
      if (_isLocalNetworkBlocked(e)) {
        _reportBlocked(e);
      } else {
        logger.error('LAN send failed: $e');
      }
      return false;
    }
  }

  Future<void> _broadcast(Uint8List datagram) async {
    for (final address in await _broadcastAddresses()) {
      _send(datagram, address, lanPort);
    }
  }

  static const _wanInterfacePrefixes = [
    'pdp_ip',
    'rmnet',
    'ccmni',
    'utun',
    'ipsec',
    'tun',
    'ppp',
    'docker',
    'veth',
  ];

  static const Duration _broadcastTargetsTtl = Duration(seconds: 10);
  List<InternetAddress> _broadcastTargets = const [];
  DateTime _broadcastTargetsAt = DateTime.fromMillisecondsSinceEpoch(0);

  Future<List<InternetAddress>> _broadcastAddresses() async {
    final now = DateTime.now();
    if (now.difference(_broadcastTargetsAt) < _broadcastTargetsTtl) {
      return _broadcastTargets;
    }
    final addresses = await _lanAddresses();
    if (addresses == null) return const [];
    _broadcastTargets = [
      for (final address in addresses)
        InternetAddress.fromRawAddress(
          Uint8List.fromList([...address.rawAddress.take(3), 255]),
        ),
    ];
    _broadcastTargetsAt = now;
    return _broadcastTargets;
  }

  Future<void> _primeLocalNetwork() async {
    final addresses = await _lanAddresses();
    if (addresses == null) return;
    for (final address in addresses) {
      final octets = address.rawAddress;
      _send(
        Uint8List(1),
        InternetAddress.fromRawAddress(
          Uint8List.fromList([
            octets[0],
            octets[1],
            octets[2],
            octets[3] == 1 ? 2 : 1,
          ]),
        ),
        lanPort,
      );
    }
  }

  Future<List<InternetAddress>?> _lanAddresses() async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
      );
      return [
        for (final interface in interfaces)
          if (!_wanInterfacePrefixes.any(
            interface.name.toLowerCase().startsWith,
          ))
            for (final address in interface.addresses)
              if (!address.isLoopback && !address.isLinkLocal) address,
      ];
    } catch (_) {
      return null;
    }
  }

  bool _isLocalNetworkBlocked(Object e) {
    if (!Platform.isIOS && !Platform.isMacOS) return false;
    if (e is! SocketException) return false;
    final code = e.osError?.errorCode;
    return code == 65 || code == 51;
  }

  void _reportBlocked(Object e) {
    if (_blockedReported) return;
    _blockedReported = true;
    logger.error('Local network is blocked: $e');
    onLocalNetworkBlocked?.call();
  }

  Future<void> stop() async {
    _stopped = true;
    _beacon?.cancel();
    _beacon = null;
    _advertisement = null;
    _consoles.clear();
    await _streamSubscription?.cancel();
    _streamSubscription = null;
    _tunnelId = null;
    await _socketSubscription?.cancel();
    _socketSubscription = null;
    _socket?.close();
    _socket = null;
    _cache.clear();
    _client.close(force: true);
  }
}
