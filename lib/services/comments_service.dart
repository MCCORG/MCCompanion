import 'dart:convert';

import 'package:http/http.dart' as http;

import '../constants/app_constants.dart';
import 'api_client_base.dart';

class ServerComment {
  final int id;
  final String uid;
  final String username;
  final String? avatarUrl;
  final String content;
  final DateTime createdAt;

  const ServerComment({
    required this.id,
    required this.uid,
    required this.username,
    required this.avatarUrl,
    required this.content,
    required this.createdAt,
  });

  static ServerComment? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final id = json['id'];
    final created = DateTime.tryParse('${json['createdAt']}');
    if (id is! int || created == null) return null;
    return ServerComment(
      id: id,
      uid: '${json['uid'] ?? ''}',
      username: '${json['username'] ?? ''}',
      avatarUrl: json['avatarUrl'] as String?,
      content: '${json['content'] ?? ''}',
      createdAt: created.toLocal(),
    );
  }
}

class CommentsService {
  static const Duration _timeout = Duration(seconds: 12);

  static Uri _uri(String host) => Uri.parse(
    '${AppConstants.apiBase}/api/comments/server/${Uri.encodeComponent(host)}',
  );

  static Future<({List<ServerComment> comments, bool enabled})?> fetch(
    String host,
  ) async {
    try {
      final res = await http
          .get(_uri(host), headers: await ApiClientBase.headers())
          .timeout(_timeout);
      if (res.statusCode != 200) return null;
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      final comments = [
        for (final c in (body['comments'] as List<dynamic>? ?? const []))
          ?ServerComment.fromJson(c),
      ];
      return (comments: comments, enabled: body['enabled'] != false);
    } catch (_) {
      return null;
    }
  }

  static Future<({ServerComment? comment, String? error})> post(
    String host,
    String content,
  ) async {
    try {
      final res = await http
          .post(
            _uri(host),
            headers: await ApiClientBase.headers(),
            body: jsonEncode({'content': content}),
          )
          .timeout(_timeout);
      final body = jsonDecode(res.body);
      if (res.statusCode == 201 && body is Map<String, dynamic>) {
        return (comment: ServerComment.fromJson(body['comment']), error: null);
      }
      final error = body is Map<String, dynamic> ? body['error'] : null;
      return (comment: null, error: error is String ? error : 'failed');
    } catch (_) {
      return (comment: null, error: 'network');
    }
  }

  static Future<bool> delete(int id) async {
    try {
      final res = await http
          .delete(
            Uri.parse('${AppConstants.apiBase}/api/comments/$id'),
            headers: await ApiClientBase.headers(),
          )
          .timeout(_timeout);
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }
}
