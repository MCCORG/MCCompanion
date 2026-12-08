import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:pointycastle/export.dart' as pc;
import '../bedrock_version.dart';
import '../route_session.dart';

class NetherNetProtocol {
  static const int discoveryPort = 7551;
  static const int applicationId = 0xDEADBEEF;

  static const int idDiscoveryRequest = 0x00;
  static const int idDiscoveryResponse = 0x01;
  static const int idDiscoveryMessage = 0x02;
  static const int idDiscoveryEnvelope = 0x03;
  static const int idDiscoveryEnvelopeAck = 0x04;
  static const int maxDeclaredSignal = 1140;

  static const String signalConnectRequest = 'CONNECTREQUEST';
  static const String signalConnectResponse = 'CONNECTRESPONSE';
  static const String signalCandidateAdd = 'CANDIDATEADD';
  static const String signalConnectError = 'CONNECTERROR';

  static final Uint8List keyBytes = _deriveKey();

  static pc.PaddedBlockCipher _cipher(bool forEncryption) {
    final cipher = pc.PaddedBlockCipherImpl(
      pc.PKCS7Padding(),
      pc.ECBBlockCipher(pc.AESEngine()),
    );
    cipher.init(
      forEncryption,
      pc.PaddedBlockCipherParameters<pc.KeyParameter, Null>(
        pc.KeyParameter(keyBytes),
        null,
      ),
    );
    return cipher;
  }

  static Uint8List _deriveKey() {
    final input = Uint8List(8);
    ByteData.view(input.buffer).setUint64(0, applicationId, Endian.little);
    return Uint8List.fromList(sha256.convert(input).bytes);
  }

  static Uint8List encryptPacket(Uint8List body) {
    final payload = Uint8List(body.length + 2);
    ByteData.view(payload.buffer).setUint16(0, body.length + 2, Endian.little);
    payload.setRange(2, payload.length, body);

    final encrypted = _cipher(true).process(payload);
    final signature = Hmac(sha256, keyBytes).convert(payload).bytes;

    final out = Uint8List(signature.length + encrypted.length);
    out.setRange(0, signature.length, signature);
    out.setRange(signature.length, out.length, encrypted);
    return out;
  }

  static Uint8List? decryptPacket(Uint8List input) {
    if (input.length < 48) return null;

    final signature = Uint8List.sublistView(input, 0, 32);
    final encrypted = Uint8List.sublistView(input, 32);

    Uint8List payload;
    try {
      payload = _cipher(false).process(Uint8List.fromList(encrypted));
    } catch (_) {
      return null;
    }

    final expected = Hmac(sha256, keyBytes).convert(payload).bytes;
    if (expected.length != signature.length) return null;
    var diff = 0;
    for (var i = 0; i < expected.length; i++) {
      diff |= expected[i] ^ signature[i];
    }
    if (diff != 0) return null;

    if (payload.length < 2) return null;
    return Uint8List.sublistView(payload, 2);
  }

  static Uint8List buildDiscoveryPacket({
    required int packetId,
    required int networkId,
    int recipientId = 0,
    Uint8List? tail,
  }) {
    final length = 18 + (tail?.length ?? 0);
    final body = Uint8List(length);
    final view = ByteData.view(body.buffer);
    view.setUint16(0, packetId, Endian.little);
    view.setUint64(2, networkId, Endian.little);
    view.setUint64(10, recipientId, Endian.little);
    if (tail != null) body.setRange(18, length, tail);
    return body;
  }

  static NetherNetEnvelope? parseEnvelope(Uint8List body) {
    if (body.length < 46) return null;
    final view = ByteData.view(body.buffer, body.offsetInBytes, body.length);
    final innerLength = view.getUint16(42, Endian.little);
    final end = 42 + innerLength;
    if (innerLength < 4 || end > body.length) return null;
    return NetherNetEnvelope(
      recipientId: view.getUint64(18, Endian.little),
      key: view.getUint64(26, Endian.little),
      sequence: view.getUint64(34, Endian.little),
      innerId: view.getUint16(44, Endian.little),
      inner: Uint8List.sublistView(body, 44, end),
    );
  }

  static List<Uint8List> buildEnvelopeAcks({
    required int networkId,
    required int senderId,
    required NetherNetEnvelope envelope,
  }) {
    final reference = Uint8List(24);
    final view = ByteData.view(reference.buffer);
    view.setUint64(0, senderId, Endian.little);
    view.setUint64(8, envelope.key, Endian.little);
    view.setUint64(16, envelope.sequence, Endian.little);
    final echo = Uint8List(26)..setRange(0, 24, reference);
    return [
      buildDiscoveryPacket(
        packetId: idDiscoveryEnvelope,
        networkId: networkId,
        recipientId: 1,
        tail: echo,
      ),
      buildDiscoveryPacket(
        packetId: idDiscoveryEnvelopeAck,
        networkId: networkId,
        recipientId: 1,
        tail: reference,
      ),
    ];
  }

  static Uint8List buildMessageTail({
    required int recipientId,
    required String message,
  }) {
    final data = utf8.encode(message);
    final tail = Uint8List(12 + data.length);
    final view = ByteData.view(tail.buffer);
    view.setUint64(0, recipientId, Endian.little);
    view.setUint32(
      8,
      data.length < maxDeclaredSignal ? data.length : maxDeclaredSignal,
      Endian.little,
    );
    tail.setRange(12, tail.length, data);
    return tail;
  }

  static String unsignedString(int value) =>
      BigInt.from(value).toUnsigned(64).toString();

  static int? parseUnsigned(String value) {
    final parsed = BigInt.tryParse(value);
    if (parsed == null || parsed.isNegative || parsed.bitLength > 64) {
      return null;
    }
    return parsed.toSigned(64).toInt();
  }

  static const int serverDataVersion = 7;

  static int get defaultProtocol => BedrockVersion.protocol;

  static String get defaultGameVersion => BedrockVersion.gameVersion;

  static String routeNonce({required String host, required int port}) {
    final data = utf8.encode('$host:$port|${RouteSession.id}');
    return data.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  static String randomNonce() {
    final rng = Random.secure();
    return List.generate(
      16,
      (_) => rng.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  static Uint8List buildPongData({
    required String serverName,
    required String levelName,
    int gameType = 0,
    int playerCount = 0,
    int maxPlayerCount = 10,
    bool isEditorWorld = false,
    bool isHardcore = false,
    bool acceptsOnlineAuth = true,
    bool acceptsSelfSignedAuth = true,
    String? nonce,
    int? protocol,
    String? gameVersion,
    int connectionType = 4,
    int version = serverDataVersion,
  }) {
    final builder = BytesBuilder();
    builder.addByte(version);
    _writeString(builder, serverName);
    _writeVarInt32(builder, protocol ?? defaultProtocol);
    _writeString(builder, gameVersion ?? defaultGameVersion);
    _writeString(builder, levelName);
    _writeVarInt32(builder, playerCount);
    _writeVarInt32(builder, maxPlayerCount);
    _writeVarInt32(builder, gameType);
    builder.addByte(isEditorWorld ? 1 : 0);
    builder.addByte(isHardcore ? 1 : 0);
    builder.addByte(acceptsOnlineAuth ? 1 : 0);
    builder.addByte(acceptsSelfSignedAuth ? 1 : 0);
    _writeString(builder, nonce ?? randomNonce());
    _writeVarInt32(builder, connectionType);

    final binary = builder.toBytes();
    final hex = binary.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    final hexBytes = utf8.encode(hex);

    final out = Uint8List(4 + hexBytes.length);
    ByteData.view(out.buffer).setUint32(0, hexBytes.length, Endian.little);
    out.setRange(4, out.length, hexBytes);
    return out;
  }

  static void _writeVarInt32(BytesBuilder builder, int value) {
    var u = (value << 1) & 0xffffffff;
    if (value < 0) u = (~u) & 0xffffffff;
    _writeVarUint32(builder, u);
  }

  static void _writeVarUint32(BytesBuilder builder, int value) {
    var v = value;
    while (v >= 0x80) {
      builder.addByte((v & 0x7f) | 0x80);
      v >>= 7;
    }
    builder.addByte(v);
  }

  static void _writeString(BytesBuilder builder, String value) {
    final bytes = utf8.encode(value);
    var length = bytes.length;
    while (length >= 0x80) {
      builder.addByte((length & 0x7f) | 0x80);
      length >>= 7;
    }
    builder.addByte(length);
    builder.add(bytes);
  }
}

class NetherNetEnvelope {
  final int recipientId;
  final int key;
  final int sequence;
  final int innerId;
  final Uint8List inner;

  const NetherNetEnvelope({
    required this.recipientId,
    required this.key,
    required this.sequence,
    required this.innerId,
    required this.inner,
  });
}
