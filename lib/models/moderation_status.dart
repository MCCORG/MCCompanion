class ModerationStatus {
  const ModerationStatus({this.reason, this.message});

  final String? reason;

  final String? message;

  static ModerationStatus? fromJson(Object? json) {
    if (json is! Map || json['error'] != 'chat_restricted') return null;
    return ModerationStatus(
      reason: json['reason'] as String?,
      message: json['message'] as String?,
    );
  }
}
