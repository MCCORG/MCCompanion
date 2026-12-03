import 'dart:convert';
import 'dart:io';

import '../route_session.dart';
import 'nethernet_protocol.dart';

class NetherNetRelayClient {
  final String host;
  final int port;

  NetherNetRelayClient({required this.host, this.port = 8787});

  final HttpClient _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 8);

  Uri _uri(String path, [Map<String, String>? query]) => Uri(
    scheme: 'http',
    host: host,
    port: port,
    path: path,
    queryParameters: query,
  );

  Future<({String answer, List<String> candidates})?> sendOffer({
    required int connectionId,
    required int networkId,
    required String sdp,
    String? nonce,
  }) async {
    final body = jsonEncode({
      'connectionId': NetherNetProtocol.unsignedString(connectionId),
      'networkId': NetherNetProtocol.unsignedString(networkId),
      'sdp': sdp,
      'sessionId': RouteSession.id,
      'nonce': ?nonce,
    });
    final json = await _post('/nethernet/offer', body);
    final answer = json?['answer'];
    if (answer is! String || answer.isEmpty || answer.length > _maxSignal) {
      return null;
    }
    // `cast<String>()` is lazy and would throw later, outside any try, on a
    // malformed entry. Keep only well-formed candidates up front.
    final raw = json?['candidates'];
    final candidates = raw is List
        ? raw
              .whereType<String>()
              .where((c) => c.isNotEmpty && c.length <= _maxSignal)
              .take(_maxCandidates)
              .toList()
        : const <String>[];
    return (answer: answer, candidates: candidates);
  }

  static const int _signalingPort = 19132;

  Future<({int protocol, String version})?> fetchInfo() async {
    final results = await Future.wait([
      _readInfo(
        Uri(scheme: 'http', host: host, port: _signalingPort, path: '/v1/join'),
      ),
      _readInfo(_uri('/nethernet/info')),
    ]);
    return results[0] ?? results[1];
  }

  Future<({int protocol, String version})?> _readInfo(Uri uri) async {
    try {
      final request = await _client.getUrl(uri).timeout(_infoTimeout);
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final response = await request.close().timeout(_infoTimeout);
      final text = await response
          .transform(utf8.decoder)
          .join()
          .timeout(_infoTimeout);
      if (response.statusCode != 200) return null;
      final json = jsonDecode(text);
      if (json is! Map) return null;
      final protocol = json['protocol'];
      final version = json['version'];
      if (protocol is! int || version is! String) return null;
      return (protocol: protocol, version: version);
    } catch (_) {
      return null;
    }
  }

  Future<bool> sendCandidate({
    required int connectionId,
    required String candidate,
  }) async {
    final body = jsonEncode({
      'connectionId': NetherNetProtocol.unsignedString(connectionId),
      'candidate': candidate,
    });
    final json = await _post('/nethernet/candidate', body);
    return json?['ok'] == true;
  }

  static const Duration _timeout = Duration(seconds: 15);
  static const int _maxSignal = 16 * 1024;
  static const int _maxCandidates = 32;
  static const Duration _infoTimeout = Duration(seconds: 3);

  Future<Map<String, dynamic>?> _post(String path, String body) async {
    try {
      final request = await _client.postUrl(_uri(path)).timeout(_timeout);
      request.headers.contentType = ContentType.json;
      request.write(body);
      final response = await request.close().timeout(_timeout);
      final text = await response
          .transform(utf8.decoder)
          .join()
          .timeout(_timeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException('${response.statusCode}: $text');
      }
      final decoded = jsonDecode(text);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  void close() => _client.close(force: true);
}
