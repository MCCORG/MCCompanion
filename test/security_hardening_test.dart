import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:MCCompanion/network/nethernet/nethernet_relay_client.dart';
import 'package:MCCompanion/services/user_service.dart';
import 'package:MCCompanion/util/deep_link.dart';
import 'package:MCCompanion/util/pack_file_picker.dart';
import 'package:MCCompanion/util/safe_url.dart';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';

const _api = 'https://api.mccompanion.net';

void main() {
  group('Deep link usernames cannot steer API requests', () {
    // This is the payload from the report: decoded by Uri.pathSegments it
    // becomes "../../../admin/feedback/7/messages?".
    final hostile = Uri.parse(
      'mccompanion://user/..%2F..%2F..%2Fadmin%2Ffeedback%2F7%2Fmessages%3F',
    ).pathSegments.first;

    test('the raw value used to escape /api/users/me/friends/', () {
      final before = Uri.parse('$_api/api/users/me/friends/$hostile');
      expect(before.path, '/api/admin/feedback/7/messages');
    });

    test('encodePathSegment keeps it inside one path segment', () {
      final after = Uri.parse(
        '$_api/api/users/me/friends/${UserService.encodePathSegment(hostile)}',
      );
      expect(after.path, startsWith('/api/users/me/friends/'));
      expect(after.pathSegments.length, 5);
      expect(after.pathSegments.last, hostile);
      expect(after.hasQuery, isFalse);
    });

    test('dot segments are refused, since encoding cannot neutralise them', () {
      // Dart decodes %2E back to "." and still resolves it, which is why
      // these must be rejected rather than encoded.
      expect(Uri.parse('$_api/api/users/%2E%2E/profile').path, '/api/profile');
      for (final value in ['.', '..', '']) {
        expect(
          () => UserService.encodePathSegment(value),
          throwsArgumentError,
          reason: '"$value"',
        );
      }
    });

    test('isValidDeepLinkUsername only accepts username characters', () {
      expect(isValidDeepLinkUsername('steve_123'), isTrue);
      expect(isValidDeepLinkUsername('Alex'), isTrue);
      expect(isValidDeepLinkUsername(hostile), isFalse);
      expect(isValidDeepLinkUsername('..'), isFalse);
      expect(isValidDeepLinkUsername('a/b'), isFalse);
      expect(isValidDeepLinkUsername('a?b'), isFalse);
      expect(isValidDeepLinkUsername('a#b'), isFalse);
      expect(isValidDeepLinkUsername('a%2Fb'), isFalse);
      expect(isValidDeepLinkUsername(''), isFalse);
      expect(isValidDeepLinkUsername('a' * 33), isFalse);
    });
  });

  group('safeWebUri only lets web links through', () {
    test('accepts https and http links', () {
      expect(safeWebUri('https://example.com/x')?.host, 'example.com');
      expect(safeWebUri('http://example.com')?.scheme, 'http');
      expect(
        safeWebUri('discord.gg/abc')?.toString(),
        'https://discord.gg/abc',
      );
    });

    test('rejects protocol handlers that can start local programs', () {
      for (final raw in [
        'file:///C:/Windows/System32/calc.exe',
        'ms-msdt:/id PCWDiagnostic',
        'search-ms:query=x&crumb=location:\\\\evil\\share',
        'intent://scan/#Intent;scheme=zxing;end',
        'javascript:alert(1)',
        'smb://evil/share',
        'mailto:a@b.c',
      ]) {
        expect(safeWebUri(raw), isNull, reason: raw);
      }
    });

    test('rejects empty, malformed and credential-carrying links', () {
      expect(safeWebUri(null), isNull);
      expect(safeWebUri('   '), isNull);
      expect(safeWebUri('https://'), isNull);
      expect(safeWebUri('https://user:pass@example.com'), isNull);
    });

    test('allowHttp: false requires https', () {
      expect(safeWebUri('http://microsoft.com/link', allowHttp: false), isNull);
      expect(
        safeWebUri('https://microsoft.com/link', allowHttp: false),
        isNotNull,
      );
    });
  });

  group('Resource pack size limits', () {
    List<int> zip(Archive archive) => ZipEncoder().encode(archive);

    Archive bedrockPack() {
      final manifest = utf8.encode(
        jsonEncode({
          'header': {'name': 'Test pack'},
          'modules': [
            {'type': 'resources'},
          ],
        }),
      );
      return Archive()
        ..addFile(ArchiveFile('manifest.json', manifest.length, manifest))
        ..addFile(ArchiveFile('textures/a.png', 3, [1, 2, 3]));
    }

    test('a normal pack is still accepted', () {
      final result = inspectPackBytes(zip(bedrockPack()));
      expect(result.format, PackFormat.bedrock);
      expect(result.name, 'Test pack');
    });

    test('a file over the compressed limit is refused before decoding', () {
      // Only the length is looked at, so a sparse list is enough here.
      final huge = Uint8List(maxPackFileBytes + 1);
      expect(inspectPackBytes(huge).format, PackFormat.tooLarge);
    });

    test('declared uncompressed size over the limit is refused', () {
      final bomb = Archive();
      final half = maxPackUncompressedBytes ~/ 2 + 1;
      bomb.addFile(ArchiveFile('a.bin', half, Uint8List(0)));
      bomb.addFile(ArchiveFile('b.bin', half, Uint8List(0)));
      expect(packArchiveTooLarge(bomb), isTrue);
      expect(packArchiveTooLarge(bedrockPack()), isFalse);
    });

    test('too many entries is refused', () {
      final many = Archive();
      for (var i = 0; i <= maxPackEntries; i++) {
        many.addFile(ArchiveFile('f$i', 0, Uint8List(0)));
      }
      expect(packArchiveTooLarge(many), isTrue);
    });

    test('readStreamBounded aborts as soon as the limit is exceeded', () async {
      var chunksEmitted = 0;
      Stream<List<int>> chunks(int count, int size) async* {
        for (var i = 0; i < count; i++) {
          chunksEmitted++;
          yield Uint8List(size);
        }
      }

      final ok = await readStreamBounded(chunks(3, 4), maxBytes: 12);
      expect(ok.tooLarge, isFalse);
      expect(ok.bytes?.length, 12);

      chunksEmitted = 0;
      final tooBig = await readStreamBounded(chunks(10, 4), maxBytes: 10);
      expect(tooBig.tooLarge, isTrue);
      expect(tooBig.bytes, isNull);
      expect(chunksEmitted, 3);
    });
  });

  group('NetherNet relay answers are validated', () {
    late HttpServer server;
    late Object? Function() respond;

    setUp(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        await request.drain<void>();
        request.response
          ..headers.contentType = ContentType.json
          ..write(jsonEncode(respond()));
        await request.response.close();
      });
    });

    tearDown(() => server.close(force: true));

    Future<({String answer, List<String> candidates})?> offer() {
      final client = NetherNetRelayClient(host: '127.0.0.1', port: server.port);
      return client
          .sendOffer(connectionId: 1, networkId: 2, sdp: 'v=0')
          .whenComplete(client.close);
    }

    test(
      'malformed candidates are dropped instead of throwing later',
      () async {
        respond = () => {
          'answer': 'v=0 answer',
          'candidates': ['candidate:1', 42, null, '', 'candidate:2'],
        };
        final result = await offer();
        expect(result, isNotNull);
        // Iterating used to throw a TypeError on 42 with `cast<String>()`.
        expect(result!.candidates, ['candidate:1', 'candidate:2']);
      },
    );

    test('a missing or non-string answer is rejected', () async {
      respond = () => {'answer': 123, 'candidates': []};
      expect(await offer(), isNull);
      respond = () => ['not', 'an', 'object'];
      expect(await offer(), isNull);
    });

    test('oversized answers and candidate floods are capped', () async {
      respond = () => {'answer': 'x' * (17 * 1024), 'candidates': []};
      expect(await offer(), isNull);

      respond = () => {
        'answer': 'ok',
        'candidates': List.generate(500, (i) => 'candidate:$i'),
      };
      expect((await offer())!.candidates.length, 32);
    });
  });
}
