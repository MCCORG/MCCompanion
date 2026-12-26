import 'social_badge.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'api_client_base.dart';
import 'feedback_service.dart';
import '../constants/app_constants.dart';
import '../models/moderation_status.dart';
import '../models/user_model.dart';

typedef SocialInit = ({
  UserModel? user,
  List<FriendModel> friends,
  List<FriendRequest> friendRequests,
  int unreadMessageCount,
  int unreadNotifCount,
});

/// Why the profile could not be loaded, so the app does not blame the
/// connection for an answer the server did give.
enum SocialInitFailure { offline, blocked, server }

class UserService {
  static const String _base = AppConstants.apiBase;
  static const Duration _timeout = Duration(seconds: 8);

  static String encodePathSegment(String value) {
    if (value.isEmpty || value == '.' || value == '..') {
      throw ArgumentError.value(value, 'value', 'not a valid path segment');
    }
    return Uri.encodeComponent(value);
  }

  static bool _isAdmin = false;
  static bool get isAdmin => _isAdmin;

  static ModerationStatus? _moderation;
  static ModerationStatus? get moderation =>
      _moderation?.isActive == true ? _moderation : null;

  static UserModel? _cachedMe;

  static String? get knownUsername =>
      _cachedMe?.username ?? _cachedSocial?.user?.username;
  static DateTime? _cachedMeAt;
  static Future<UserModel?>? _meInFlight;
  static int _epoch = 0;

  static const _meCacheTtl = Duration(seconds: 30);

  static Future<UserModel?> getMe({bool forceRefresh = false}) {
    if (!forceRefresh) {
      final at = _cachedMeAt;
      if (_cachedMe != null &&
          at != null &&
          DateTime.now().difference(at) < _meCacheTtl) {
        return Future.value(_cachedMe);
      }
      final pending = _meInFlight;
      if (pending != null) return pending;
    }

    final future = _fetchMe();
    _meInFlight = future;
    return future.whenComplete(() {
      if (identical(_meInFlight, future)) _meInFlight = null;
    });
  }

  static Future<UserModel?> _fetchMe() async {
    final epoch = _epoch;
    try {
      final res = await http
          .get(
            Uri.parse('$_base/api/users/me'),
            headers: await ApiClientBase.headers(),
          )
          .timeout(_timeout);
      if (res.statusCode == 200) {
        final body = jsonDecode(res.body) as Map<String, dynamic>;
        _isAdmin = body['isAdmin'] as bool? ?? false;
        _moderation = ModerationStatus.fromJson(body['moderation']);
        final user = UserModel.fromJson(body['user'] as Map<String, dynamic>);
        if (epoch != _epoch) return user;
        _cachedMe = user;
        _cachedMeAt = DateTime.now();
        return user;
      }
    } catch (e) {
      debugPrint('[UserService.getMe] $e');
    }
    return null;
  }

  static Future<void> reportPlaying(String host, int port) async {
    try {
      final headers = await ApiClientBase.headers();
      if (!headers.containsKey('Authorization')) return;
      await http
          .post(
            Uri.parse('$_base/api/users/me/playing'),
            headers: headers,
            body: jsonEncode({'remoteIP': host, 'remotePort': port}),
          )
          .timeout(_timeout);
    } catch (e) {
      debugPrint('[UserService.reportPlaying] $e');
    }
  }

  static void invalidateMe() {
    _epoch++;
    _meInFlight = null;
    _socialInFlight = null;
    _cachedMe = null;
    _cachedMeAt = null;
    _cachedSocial = null;
    _cachedSocialAt = null;
    SocialBadge.reset();
  }

  static const termsVersion = '2026-11-14';

  static Future<bool> sendVerificationEmail() async {
    try {
      final res = await http
          .post(
            Uri.parse('$_base/api/auth/send-verification'),
            headers: await ApiClientBase.headers(),
          )
          .timeout(_timeout);
      return res.statusCode == 200;
    } catch (e) {
      debugPrint('[UserService.sendVerificationEmail] $e');
      return false;
    }
  }

  static Future<({UserModel? user, String? error, String? message})> register({
    required String username,
    required bool acceptedTerms,
    String? displayName,
  }) async {
    try {
      final res = await http
          .post(
            Uri.parse('$_base/api/users/register'),
            headers: await ApiClientBase.headers(),
            body: jsonEncode({
              'username': username,
              if (displayName?.isNotEmpty == true) 'displayName': displayName,
              'acceptedTerms': acceptedTerms,
              'termsVersion': termsVersion,
            }),
          )
          .timeout(_timeout);
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 201) {
        invalidateMe();
        return (
          user: UserModel.fromJson(body['user'] as Map<String, dynamic>),
          error: null,
          message: null,
        );
      }

      return (
        user: null,
        error: body['error'] as String?,
        message: body['message'] as String?,
      );
    } catch (e) {
      debugPrint('[UserService.register] $e');
      return (user: null, error: 'network_error', message: null);
    }
  }

  static Future<UserModel?> updateMe({
    String? displayName,
    String? avatarUrl,
    String? bio,
    bool? appearOffline,
    bool? shareServer,
  }) async {
    try {
      final res = await http
          .patch(
            Uri.parse('$_base/api/users/me'),
            headers: await ApiClientBase.headers(),
            body: jsonEncode({
              'displayName': ?displayName,
              'avatarUrl': ?avatarUrl,
              'bio': ?bio,
              'appearOffline': ?appearOffline,
              'shareServer': ?shareServer,
            }),
          )
          .timeout(_timeout);
      if (res.statusCode == 200) {
        final user = UserModel.fromJson(
          (jsonDecode(res.body) as Map<String, dynamic>)['user']
              as Map<String, dynamic>,
        );
        _cachedMe = null;
        _cachedMeAt = null;
        _cachedSocial = null;
        _cachedSocialAt = null;
        return await getMe(forceRefresh: true) ?? user;
      }
    } catch (e) {
      debugPrint('[UserService.updateMe] $e');
    }
    return null;
  }

  static Future<({UserModel? user, String? error})> uploadAvatar(
    File file,
  ) async {
    try {
      final ext = file.path.split('.').last.toLowerCase();
      final mime = switch (ext) {
        'png' => 'image/png',
        'webp' => 'image/webp',
        'gif' => 'image/gif',
        _ => 'image/jpeg',
      };

      final bytes = await file.readAsBytes();
      final presignRes = await http
          .post(
            Uri.parse('$_base/api/users/me/avatar/presign'),
            headers: await ApiClientBase.headers(),
            body: jsonEncode({'mime': mime, 'size': bytes.length}),
          )
          .timeout(_timeout);
      if (presignRes.statusCode != 200) {
        final b = jsonDecode(presignRes.body) as Map<String, dynamic>;
        return (user: null, error: b['message'] as String? ?? 'presign_failed');
      }
      final presignBody = jsonDecode(presignRes.body) as Map<String, dynamic>;
      final uploadUrl = presignBody['uploadUrl'] as String;
      final r2Key = presignBody['r2Key'] as String;

      final putRes = await http
          .put(
            Uri.parse(uploadUrl),
            headers: {'Content-Type': mime},
            body: bytes,
          )
          .timeout(const Duration(seconds: 60));
      if (putRes.statusCode != 200) {
        return (user: null, error: 'upload_failed');
      }

      final confirmRes = await http
          .post(
            Uri.parse('$_base/api/users/me/avatar/confirm'),
            headers: await ApiClientBase.headers(),
            body: jsonEncode({'r2Key': r2Key}),
          )
          .timeout(_timeout);
      final confirmBody = jsonDecode(confirmRes.body) as Map<String, dynamic>;
      if (confirmRes.statusCode == 200) {
        return (
          user: UserModel.fromJson(confirmBody['user'] as Map<String, dynamic>),
          error: null,
        );
      }
      return (
        user: null,
        error: confirmBody['message'] as String? ?? 'confirm_failed',
      );
    } catch (e) {
      debugPrint('[UserService.uploadAvatar] $e');
      return (user: null, error: 'network_error');
    }
  }

  static Future<UserModel?> removeAvatar() async {
    try {
      final res = await http
          .delete(
            Uri.parse('$_base/api/users/me/avatar'),
            headers: await ApiClientBase.headers(),
          )
          .timeout(_timeout);
      if (res.statusCode == 200) {
        return UserModel.fromJson(
          (jsonDecode(res.body) as Map<String, dynamic>)['user']
              as Map<String, dynamic>,
        );
      }
    } catch (e) {
      debugPrint('[UserService.removeAvatar] $e');
    }
    return null;
  }

  static Future<
    ({String? userCode, String? verificationUri, int? expiresIn, String? error})
  >
  startXboxLink() async {
    try {
      final res = await http
          .post(
            Uri.parse('$_base/api/users/me/xbox/start'),
            headers: await ApiClientBase.headers(),
          )
          .timeout(const Duration(seconds: 35));
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 200) {
        return (
          userCode: body['userCode'] as String?,
          verificationUri: body['verificationUri'] as String?,
          expiresIn: body['expiresIn'] as int?,
          error: null,
        );
      }
      return (
        userCode: null,
        verificationUri: null,
        expiresIn: null,
        error: body['error'] as String?,
      );
    } catch (e) {
      debugPrint('[UserService.startXboxLink] $e');
      return (
        userCode: null,
        verificationUri: null,
        expiresIn: null,
        error: 'network_error',
      );
    }
  }

  static Future<({String status, String? gamertag, String? error})>
  getXboxStatus() async {
    try {
      final res = await http
          .get(
            Uri.parse('$_base/api/users/me/xbox/status'),
            headers: await ApiClientBase.headers(),
          )
          .timeout(_timeout);
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      return (
        status: body['status'] as String? ?? 'none',
        gamertag: body['gamertag'] as String?,
        error: body['error'] as String?,
      );
    } catch (e) {
      debugPrint('[UserService.getXboxStatus] $e');
      return (status: 'error', gamertag: null, error: 'network_error');
    }
  }

  static Future<bool> unlinkXbox() async {
    try {
      final res = await http
          .delete(
            Uri.parse('$_base/api/users/me/xbox'),
            headers: await ApiClientBase.headers(),
          )
          .timeout(_timeout);
      return res.statusCode == 200;
    } catch (e) {
      debugPrint('[UserService.unlinkXbox] $e');
      return false;
    }
  }

  static Future<bool> unlinkBedrockAccount(String xuid) async {
    try {
      final res = await http
          .delete(
            Uri.parse('$_base/api/users/me/xbox/${Uri.encodeComponent(xuid)}'),
            headers: await ApiClientBase.headers(),
          )
          .timeout(_timeout);
      return res.statusCode == 200;
    } catch (e) {
      debugPrint('[UserService.unlinkBedrockAccount] $e');
      return false;
    }
  }

  static Future<
    ({String? userCode, String? verificationUri, int? expiresIn, String? error})
  >
  startJavaLink() async {
    try {
      final res = await http
          .post(
            Uri.parse('$_base/api/users/me/java/start'),
            headers: await ApiClientBase.headers(),
          )
          .timeout(const Duration(seconds: 35));
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 200) {
        return (
          userCode: body['userCode'] as String?,
          verificationUri: body['verificationUri'] as String?,
          expiresIn: body['expiresIn'] as int?,
          error: null,
        );
      }
      return (
        userCode: null,
        verificationUri: null,
        expiresIn: null,
        error: body['error'] as String?,
      );
    } catch (e) {
      debugPrint('[UserService.startJavaLink] $e');
      return (
        userCode: null,
        verificationUri: null,
        expiresIn: null,
        error: 'network_error',
      );
    }
  }

  static Future<
    ({String status, String? javaUsername, String? javaUuid, String? error})
  >
  getJavaStatus() async {
    try {
      final res = await http
          .get(
            Uri.parse('$_base/api/users/me/java/status'),
            headers: await ApiClientBase.headers(),
          )
          .timeout(_timeout);
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      return (
        status: body['status'] as String? ?? 'none',
        javaUsername: body['javaUsername'] as String?,
        javaUuid: body['javaUuid'] as String?,
        error: body['error'] as String?,
      );
    } catch (e) {
      debugPrint('[UserService.getJavaStatus] $e');
      return (
        status: 'error',
        javaUsername: null,
        javaUuid: null,
        error: 'network_error',
      );
    }
  }

  static Future<bool> unlinkJava() async {
    try {
      final res = await http
          .delete(
            Uri.parse('$_base/api/users/me/java'),
            headers: await ApiClientBase.headers(),
          )
          .timeout(_timeout);
      return res.statusCode == 200;
    } catch (e) {
      debugPrint('[UserService.unlinkJava] $e');
      return false;
    }
  }

  static Future<bool> unlinkJavaAccount(String javaUuid) async {
    try {
      final res = await http
          .delete(
            Uri.parse(
              '$_base/api/users/me/java/${Uri.encodeComponent(javaUuid)}',
            ),
            headers: await ApiClientBase.headers(),
          )
          .timeout(_timeout);
      return res.statusCode == 200;
    } catch (e) {
      debugPrint('[UserService.unlinkJavaAccount] $e');
      return false;
    }
  }

  static SocialInit? _cachedSocial;
  static DateTime? _cachedSocialAt;
  static Future<SocialInit?>? _socialInFlight;

  static SocialInitFailure? _socialFailure;

  /// Set when the last [getSocialInit] returned null because of an error.
  static SocialInitFailure? get socialFailure => _socialFailure;

  static const SocialInit _notRegistered = (
    user: null,
    friends: [],
    friendRequests: [],
    unreadMessageCount: 0,
    unreadNotifCount: 0,
  );

  /// Reads an answer other than 200. An account without a profile is not a
  /// failure: it has to reach the registration screen.
  @visibleForTesting
  static ({SocialInit? init, SocialInitFailure? failure}) readSocialInitError(
    int statusCode,
    String body,
  ) {
    if (statusCode == 403) {
      Object? error;
      try {
        final json = jsonDecode(body);
        if (json is Map) error = json['error'];
      } on FormatException {
        // Not from our API, so it says nothing about a ban.
      }
      if (error == 'not_registered') {
        return (init: _notRegistered, failure: null);
      }
      if (error == 'forbidden') {
        return (init: null, failure: SocialInitFailure.blocked);
      }
    }
    return (init: null, failure: SocialInitFailure.server);
  }

  static const _socialCacheTtl = Duration(seconds: 30);

  static Future<SocialInit?> getSocialInit({bool forceRefresh = false}) {
    if (!forceRefresh) {
      final at = _cachedSocialAt;
      if (_cachedSocial != null &&
          at != null &&
          DateTime.now().difference(at) < _socialCacheTtl) {
        return Future.value(_cachedSocial);
      }
      final pending = _socialInFlight;
      if (pending != null) return pending;
    }

    final future = _fetchSocialInit();
    _socialInFlight = future;
    return future.whenComplete(() {
      if (identical(_socialInFlight, future)) _socialInFlight = null;
    });
  }

  static Future<void> warmSocialInit() async {
    try {
      await getSocialInit();
    } catch (e) {
      debugPrint('[UserService] warmSocialInit failed: $e');
    }
  }

  static Future<SocialInit?> _fetchSocialInit() async {
    final epoch = _epoch;
    _socialFailure = null;
    try {
      final res = await http
          .get(
            Uri.parse('$_base/api/users/me/social-init'),
            headers: await ApiClientBase.headers(),
          )
          .timeout(_timeout);
      if (res.statusCode == 200 && epoch == _epoch) {
        final body = jsonDecode(res.body) as Map<String, dynamic>;
        _isAdmin = body['isAdmin'] as bool? ?? false;
        FeedbackService.unreadTickets.value =
            (body['unreadTicketCount'] as num?)?.toInt() ?? 0;
        final result = (
          user: body['user'] != null
              ? UserModel.fromJson(body['user'] as Map<String, dynamic>)
              : null,
          friends: (body['friends'] as List<dynamic>)
              .map((e) => FriendModel.fromJson(e as Map<String, dynamic>))
              .toList(),
          friendRequests: (body['friendRequests'] as List<dynamic>)
              .map((e) => FriendRequest.fromJson(e as Map<String, dynamic>))
              .toList(),
          unreadMessageCount:
              (body['unreadMessageCount'] as num?)?.toInt() ?? 0,
          unreadNotifCount: (body['unreadNotifCount'] as num?)?.toInt() ?? 0,
        );
        _cachedSocial = result;
        _cachedSocialAt = DateTime.now();
        SocialBadge.pendingRequests.value = result.friendRequests.length;
        return result;
      }
      if (res.statusCode != 200) {
        debugPrint('[UserService.getSocialInit] status ${res.statusCode}');
        final answer = readSocialInitError(res.statusCode, res.body);
        if (epoch == _epoch) _socialFailure = answer.failure;
        return answer.init;
      }
    } catch (e) {
      debugPrint('[UserService.getSocialInit] $e');
      if (epoch == _epoch) {
        _socialFailure =
            e is TimeoutException ||
                e is IOException ||
                e is http.ClientException
            ? SocialInitFailure.offline
            : SocialInitFailure.server;
      }
    }
    return null;
  }

  static Future<List<FriendModel>> getFriends() async {
    try {
      final res = await http
          .get(
            Uri.parse('$_base/api/users/me/friends'),
            headers: await ApiClientBase.headers(),
          )
          .timeout(_timeout);
      if (res.statusCode == 200) {
        final list =
            (jsonDecode(res.body) as Map<String, dynamic>)['friends']
                as List<dynamic>;
        return list
            .map((e) => FriendModel.fromJson(e as Map<String, dynamic>))
            .toList();
      }
    } catch (e) {
      debugPrint('[UserService.getFriends] $e');
    }
    return [];
  }

  static Future<List<FriendRequest>> getFriendRequests() async {
    try {
      final res = await http
          .get(
            Uri.parse('$_base/api/users/me/friend-requests'),
            headers: await ApiClientBase.headers(),
          )
          .timeout(_timeout);
      if (res.statusCode == 200) {
        final list =
            (jsonDecode(res.body) as Map<String, dynamic>)['requests']
                as List<dynamic>;
        final requests = list
            .map((e) => FriendRequest.fromJson(e as Map<String, dynamic>))
            .toList();
        SocialBadge.pendingRequests.value = requests.length;
        return requests;
      }
    } catch (e) {
      debugPrint('[UserService.getFriendRequests] $e');
    }
    return [];
  }

  static Future<void> sessionHeartbeat() async {
    try {
      await http
          .post(
            Uri.parse('$_base/api/users/me/session/heartbeat'),
            headers: await ApiClientBase.headers(),
          )
          .timeout(_timeout);
    } catch (e) {
      debugPrint('[UserService.sessionHeartbeat] $e');
    }
  }

  static Future<String?> getFriendInviteUrl() async {
    try {
      final res = await http
          .get(
            Uri.parse('$_base/api/users/me/friend-invite'),
            headers: await ApiClientBase.headers(),
          )
          .timeout(_timeout);
      if (res.statusCode == 200) {
        return (jsonDecode(res.body) as Map<String, dynamic>)['url'] as String?;
      }
    } catch (e) {
      debugPrint('[UserService.getFriendInviteUrl] $e');
    }
    return null;
  }

  static const nowFriends = 'now_friends';

  static Future<String?> sendFriendRequest(
    String username, {
    String? invite,
  }) async {
    try {
      final res = await http
          .post(
            Uri.parse(
              '$_base/api/users/me/friends/${encodePathSegment(username)}',
            ),
            headers: await ApiClientBase.headers(),
            body: invite == null ? null : jsonEncode({'invite': invite}),
          )
          .timeout(_timeout);
      if (res.statusCode == 201) {
        final status = (jsonDecode(res.body) as Map<String, dynamic>)['status'];
        return status == 'friends' ? nowFriends : null;
      }
      return (jsonDecode(res.body) as Map<String, dynamic>)['error'] as String?;
    } catch (e) {
      debugPrint('[UserService.sendFriendRequest] $e');
      return 'network_error';
    }
  }

  static Future<bool> acceptFriendRequest(String username) async {
    try {
      final res = await http
          .patch(
            Uri.parse(
              '$_base/api/users/me/friends/${encodePathSegment(username)}/accept',
            ),
            headers: await ApiClientBase.headers(),
          )
          .timeout(_timeout);
      return res.statusCode == 200;
    } catch (e) {
      debugPrint('[UserService.acceptFriendRequest] $e');
      return false;
    }
  }

  static Future<bool> removeFriend(String username) async {
    try {
      final res = await http
          .delete(
            Uri.parse(
              '$_base/api/users/me/friends/${encodePathSegment(username)}',
            ),
            headers: await ApiClientBase.headers(),
          )
          .timeout(_timeout);
      return res.statusCode == 200;
    } catch (e) {
      debugPrint('[UserService.removeFriend] $e');
      return false;
    }
  }

  static Future<UserModel?> getProfile(String username) async {
    try {
      final res = await http
          .get(
            Uri.parse(
              '$_base/api/users/${encodePathSegment(username)}/profile',
            ),
            headers: await ApiClientBase.headers(),
          )
          .timeout(_timeout);
      if (res.statusCode == 200) {
        return UserModel.fromJson(
          (jsonDecode(res.body) as Map<String, dynamic>)['user']
              as Map<String, dynamic>,
        );
      }
    } catch (e) {
      debugPrint('[UserService.getProfile] $e');
    }
    return null;
  }

  static Future<String> getFriendshipStatus(String username) async {
    try {
      final res = await http
          .get(
            Uri.parse(
              '$_base/api/users/me/friendship/${encodePathSegment(username)}',
            ),
            headers: await ApiClientBase.headers(),
          )
          .timeout(_timeout);
      if (res.statusCode == 200) {
        return (jsonDecode(res.body) as Map<String, dynamic>)['status']
                as String? ??
            'none';
      }
    } catch (e) {
      debugPrint('[UserService.getFriendshipStatus] $e');
    }
    return 'none';
  }

  static Future<
    ({
      UserModel? user,
      String friendshipStatus,
      String targetUid,
      bool isTargetAdmin,
    })
  >
  getProfileWithFriendship(String username) async {
    try {
      final res = await http
          .get(
            Uri.parse(
              '$_base/api/users/${encodePathSegment(username)}/profile',
            ),
            headers: await ApiClientBase.headers(),
          )
          .timeout(_timeout);
      if (res.statusCode == 200) {
        final body = jsonDecode(res.body) as Map<String, dynamic>;
        return (
          user: body['user'] != null
              ? UserModel.fromJson(body['user'] as Map<String, dynamic>)
              : null,
          friendshipStatus: body['friendshipStatus'] as String? ?? 'none',
          targetUid: body['targetUid'] as String? ?? '',
          isTargetAdmin: body['isAdmin'] as bool? ?? false,
        );
      }
    } catch (e) {
      debugPrint('[UserService.getProfileWithFriendship] $e');
    }
    return (
      user: null,
      friendshipStatus: 'none',
      targetUid: '',
      isTargetAdmin: false,
    );
  }

  static Future<List<UserModel>> searchUsers(String query) async {
    try {
      final uri = Uri.parse(
        '$_base/api/users/search',
      ).replace(queryParameters: {'q': query});
      final res = await http
          .get(uri, headers: await ApiClientBase.headers())
          .timeout(_timeout);
      if (res.statusCode == 200) {
        final list =
            (jsonDecode(res.body) as Map<String, dynamic>)['users']
                as List<dynamic>;
        return list
            .map((e) => UserModel.fromJson(e as Map<String, dynamic>))
            .toList();
      }
    } catch (e) {
      debugPrint('[UserService.searchUsers] $e');
    }
    return [];
  }

  static Future<bool> deleteAccount() async {
    try {
      final res = await http
          .delete(
            Uri.parse('$_base/api/users/me'),
            headers: await ApiClientBase.headers(),
          )
          .timeout(_timeout);
      return res.statusCode == 200;
    } catch (e) {
      debugPrint('[UserService.deleteAccount] $e');
      return false;
    }
  }

  static Future<bool> blockUser(String username) async {
    try {
      final res = await http
          .post(
            Uri.parse(
              '$_base/api/users/me/block/${encodePathSegment(username)}',
            ),
            headers: await ApiClientBase.headers(),
          )
          .timeout(_timeout);
      return res.statusCode == 200;
    } catch (e) {
      debugPrint('[UserService.blockUser] $e');
      return false;
    }
  }

  static Future<bool> registerPushFid(
    String fid, {
    String? replacesToken,
  }) async {
    try {
      final res = await http
          .post(
            Uri.parse('$_base/api/users/me/fcm-token'),
            headers: await ApiClientBase.headers(),
            body: jsonEncode({'fid': fid, 'replacesToken': ?replacesToken}),
          )
          .timeout(_timeout);
      return res.statusCode == 200;
    } catch (e) {
      debugPrint('[UserService.registerPushFid] $e');
      return false;
    }
  }

  static Future<void> unregisterPushFid(String fid) async {
    try {
      await http
          .delete(
            Uri.parse('$_base/api/users/me/fcm-token'),
            headers: await ApiClientBase.headers(),
            body: jsonEncode({'fid': fid}),
          )
          .timeout(_timeout);
    } catch (e) {
      debugPrint('[UserService.unregisterPushFid] $e');
    }
  }
}
