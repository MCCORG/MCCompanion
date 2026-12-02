class LinkedAccount {
  final String username;
  final String? displayName;
  final String? avatarUrl;

  const LinkedAccount({
    required this.username,
    this.displayName,
    this.avatarUrl,
  });

  static LinkedAccount? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final username = json['username'];
    if (username is! String || username.isEmpty) return null;
    return LinkedAccount(
      username: username,
      displayName: json['displayName'] as String?,
      avatarUrl: json['avatarUrl'] as String?,
    );
  }

  String get label => displayName?.isNotEmpty == true ? displayName! : username;
}

class JavaProfile {
  final String username;
  final String uuid;
  final String? headUrl;
  final LinkedAccount? mccUser;

  const JavaProfile({
    required this.username,
    required this.uuid,
    this.headUrl,
    this.mccUser,
  });

  factory JavaProfile.fromJson(Map<String, dynamic> json) => JavaProfile(
    username: json['username'] as String,
    uuid: json['uuid'] as String,
    headUrl: json['headUrl'] as String?,
    mccUser: LinkedAccount.fromJson(json['mccUser']),
  );
}

class CombinedProfile {
  final JavaProfile? java;
  final BedrockProfile? bedrock;
  final bool linked;

  const CombinedProfile({this.java, this.bedrock, this.linked = false});

  factory CombinedProfile.fromJson(Map<String, dynamic> json) =>
      CombinedProfile(
        java: json['java'] != null
            ? JavaProfile.fromJson(json['java'] as Map<String, dynamic>)
            : null,
        bedrock: json['bedrock'] != null
            ? BedrockProfile.fromJson(json['bedrock'] as Map<String, dynamic>)
            : null,
        linked: json['linked'] as bool? ?? false,
      );
}

class BedrockProfile {
  final String? gamertag;
  final String xuid;
  final int? gamerscore;
  final String? tier;
  final String? gamerpicUrl;
  final LinkedAccount? mccUser;

  const BedrockProfile({
    this.gamertag,
    required this.xuid,
    this.gamerscore,
    this.tier,
    this.gamerpicUrl,
    this.mccUser,
  });

  factory BedrockProfile.fromJson(Map<String, dynamic> json) => BedrockProfile(
    gamertag: json['gamertag'] as String?,
    xuid: json['xuid'] as String,
    gamerscore: json['gamerscore'] as int?,
    tier: json['tier'] as String?,
    gamerpicUrl: json['gamerpicUrl'] as String?,
    mccUser: LinkedAccount.fromJson(json['mccUser']),
  );

  String get floodgateUuid {
    final xuidInt = BigInt.tryParse(xuid);
    if (xuidInt == null) return '';
    final hex = xuidInt.toRadixString(16).padLeft(16, '0').padLeft(32, '0');
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  String get displayName => gamertag ?? xuid;
}
