import 'package:flutter/material.dart';
import '../../l10n/app_localizations.dart';
import '../../design/design.dart';
import '../../models/user_model.dart';
import '../../services/user_service.dart';
import '../../services/notification_api_service.dart';
import '../../screens/xbox_link_screen.dart';
import '../../screens/java_link_screen.dart';

class ProfileSettingsCard extends StatelessWidget {
  final bool appearOffline;
  final Future<void> Function(bool) onToggleAppearOffline;
  const ProfileSettingsCard({
    super.key,
    required this.appearOffline,
    required this.onToggleAppearOffline,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: DsColor.surface,
        borderRadius: DsRadius.cardR,
        border: Border.all(color: DsColor.line),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: appearOffline
                    ? DsColor.textFaint.withValues(alpha: 0.15)
                    : DsColor.success.withValues(alpha: 0.12),
                borderRadius: DsRadius.controlR,
              ),
              child: Icon(
                appearOffline
                    ? Icons.visibility_off_rounded
                    : Icons.visibility_rounded,
                size: 16,
                color: appearOffline ? DsColor.textFaint : DsColor.success,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppLocalizations.of(context)!.appearOfflineLabel,
                    style: TextStyle(
                      color: DsColor.text,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    appearOffline
                        ? AppLocalizations.of(context)!.appearOfflineOn
                        : AppLocalizations.of(context)!.appearOfflineOff,
                    style: TextStyle(color: DsColor.textFaint, fontSize: 11),
                  ),
                ],
              ),
            ),
            DsSwitch(value: appearOffline, onChanged: onToggleAppearOffline),
          ],
        ),
      ),
    );
  }
}

class ProfileServerVisibilityCard extends StatelessWidget {
  final bool shareServer;
  final bool appearOffline;
  final Future<void> Function(bool) onToggleShareServer;

  const ProfileServerVisibilityCard({
    super.key,
    required this.shareServer,
    required this.onToggleShareServer,
    this.appearOffline = false,
  });

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final active = shareServer && !appearOffline;
    final card = Container(
      decoration: BoxDecoration(
        color: DsColor.surface,
        borderRadius: DsRadius.cardR,
        border: Border.all(color: DsColor.line),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: active
                    ? DsColor.accent.withValues(alpha: 0.12)
                    : DsColor.textFaint.withValues(alpha: 0.15),
                borderRadius: DsRadius.controlR,
              ),
              child: Icon(
                active ? Icons.dns_rounded : Icons.lock_outline_rounded,
                size: 16,
                color: active ? DsColor.accent : DsColor.textFaint,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.shareServerLabel,
                    style: TextStyle(
                      color: DsColor.text,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    appearOffline
                        ? l.shareServerHiddenOffline
                        : shareServer
                        ? l.shareServerOn
                        : l.shareServerOff,
                    style: TextStyle(color: DsColor.textFaint, fontSize: 11),
                  ),
                ],
              ),
            ),
            DsSwitch(
              value: shareServer,
              onChanged: appearOffline ? null : onToggleShareServer,
            ),
          ],
        ),
      ),
    );
    return appearOffline ? Opacity(opacity: 0.6, child: card) : card;
  }
}

class ProfileLinkedAccountsCard extends StatefulWidget {
  final UserModel me;
  final Future<void> Function() onRefresh;
  const ProfileLinkedAccountsCard({
    super.key,
    required this.me,
    required this.onRefresh,
  });

  @override
  State<ProfileLinkedAccountsCard> createState() =>
      ProfileLinkedAccountsCardState();
}

class ProfileLinkedAccountsCardState extends State<ProfileLinkedAccountsCard> {
  final Set<String> _unlinking = {};

  static const _xboxGreen = Color(0xFF107C10);
  static const _javaBlue = Color(0xFF1565C0);

  Future<void> _openXboxLink() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => XboxLinkScreen(
          onLinked: () {
            Navigator.of(context).pop();
            widget.onRefresh();
          },
        ),
      ),
    );
  }

  Future<void> _openJavaLink() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => JavaLinkScreen(
          onLinked: () {
            Navigator.of(context).pop();
            widget.onRefresh();
          },
        ),
      ),
    );
  }

  Future<void> _unlinkBedrock(BedrockAccount account) async {
    final label = account.xboxGamertag ?? account.xboxXuid;
    final l = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: DsColor.surface,
        title: Text(l.unlinkXboxTitle),
        content: Text(
          l.removeLabelConfirm(label),
          style: TextStyle(color: DsColor.textSoft),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l.cancel),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(backgroundColor: DsColor.danger),
            child: Text(l.unlink),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _unlinking.add(account.xboxXuid));
    await UserService.unlinkBedrockAccount(account.xboxXuid);
    if (!mounted) return;
    setState(() => _unlinking.remove(account.xboxXuid));
    widget.onRefresh();
  }

  Future<void> _unlinkJava(JavaAccount account) async {
    final l = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: DsColor.surface,
        title: Text(l.unlinkJavaTitle),
        content: Text(
          l.removeJavaConfirm(account.javaUsername),
          style: TextStyle(color: DsColor.textSoft),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l.cancel),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(backgroundColor: DsColor.danger),
            child: Text(l.unlink),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _unlinking.add(account.javaUuid));
    await UserService.unlinkJavaAccount(account.javaUuid);
    if (!mounted) return;
    setState(() => _unlinking.remove(account.javaUuid));
    widget.onRefresh();
  }

  @override
  Widget build(BuildContext context) {
    final bedrock = widget.me.bedrockAccounts;
    final java = widget.me.javaAccounts;
    final hasAny = bedrock.isNotEmpty || java.isNotEmpty;

    return Container(
      decoration: BoxDecoration(
        color: DsColor.surface,
        borderRadius: DsRadius.cardR,
        border: Border.all(color: DsColor.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!hasAny)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: Text(
                AppLocalizations.of(context)!.linkAccountsHint,
                style: TextStyle(
                  color: DsColor.textSoft,
                  fontSize: 12,
                  height: 1.5,
                ),
              ),
            ),
          if (hasAny) ...[
            Divider(height: 1, color: DsColor.line),
            ...bedrock.map(
              (acc) => ProfileAccountRow(
                icon: Icons.sports_esports_rounded,
                color: _xboxGreen,
                name: acc.xboxGamertag ?? acc.xboxXuid,
                subtitle: AppLocalizations.of(
                  context,
                )!.accountSubtitleXbox(acc.xboxXuid),
                unlinking: _unlinking.contains(acc.xboxXuid),
                onUnlink: () => _unlinkBedrock(acc),
              ),
            ),
            ...java.map(
              (acc) => ProfileAccountRow(
                icon: Icons.videogame_asset_rounded,
                color: _javaBlue,
                name: acc.javaUsername,
                subtitle: AppLocalizations.of(
                  context,
                )!.accountSubtitleJava(acc.javaUuid),
                unlinking: _unlinking.contains(acc.javaUuid),
                onUnlink: () => _unlinkJava(acc),
              ),
            ),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Row(
              children: [
                Expanded(
                  child: ProfileLinkAccountBtn(
                    icon: Icons.sports_esports_rounded,
                    label: AppLocalizations.of(context)!.linkXbox,
                    color: _xboxGreen,
                    onTap: _openXboxLink,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ProfileLinkAccountBtn(
                    icon: Icons.videogame_asset_rounded,
                    label: AppLocalizations.of(context)!.linkJava,
                    color: _javaBlue,
                    onTap: _openJavaLink,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ProfileAccountRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String name;
  final String subtitle;
  final bool unlinking;
  final VoidCallback onUnlink;

  const ProfileAccountRow({
    super.key,
    required this.icon,
    required this.color,
    required this.name,
    required this.subtitle,
    required this.unlinking,
    required this.onUnlink,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: DsRadius.controlR,
            ),
            child: Icon(icon, color: color, size: 16),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: TextStyle(
                    color: DsColor.text,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(color: DsColor.textFaint, fontSize: 10),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: unlinking ? null : onUnlink,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: DsColor.danger.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(7),
                border: Border.all(
                  color: DsColor.danger.withValues(alpha: 0.25),
                ),
              ),
              child: unlinking
                  ? const SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(
                        color: DsColor.danger,
                        strokeWidth: 2,
                      ),
                    )
                  : Text(
                      AppLocalizations.of(context)!.unlink,
                      style: const TextStyle(
                        color: DsColor.danger,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class ProfileDangerZoneCard extends StatelessWidget {
  final Future<void> Function() onSignOut;
  final Future<void> Function() onDeleteAccount;

  const ProfileDangerZoneCard({
    super.key,
    required this.onSignOut,
    required this.onDeleteAccount,
  });

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Container(
      decoration: BoxDecoration(
        color: DsColor.surface,
        borderRadius: DsRadius.cardR,
        border: Border.all(color: DsColor.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              DsSpace.lg,
              DsSpace.md,
              DsSpace.lg,
              DsSpace.sm,
            ),
            child: Text(l.accountActions, style: DsType.caption),
          ),
          Divider(height: 1, color: DsColor.line),
          ProfileDangerRow(
            icon: Icons.logout_rounded,
            label: l.signOut,
            onTap: onSignOut,
            strong: false,
          ),
          Divider(height: 1, color: DsColor.line),
          ProfileDangerRow(
            icon: Icons.delete_forever_rounded,
            label: l.deleteAccountTitle,
            onTap: onDeleteAccount,
            strong: true,
          ),
        ],
      ),
    );
  }
}

class ProfileDangerRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final Future<void> Function() onTap;
  final bool strong;

  const ProfileDangerRow({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    required this.strong,
  });

  @override
  Widget build(BuildContext context) {
    final color = strong ? DsColor.danger : DsColor.textSoft;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: DsSpace.lg,
            vertical: DsSpace.md + 2,
          ),
          child: Row(
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: DsSpace.md),
              Text(
                label,
                style: DsType.body.copyWith(
                  color: color,
                  fontWeight: strong ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
              const Spacer(),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: DsColor.textFaint,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ProfileNotificationPrefsCard extends StatefulWidget {
  const ProfileNotificationPrefsCard({super.key});

  @override
  State<ProfileNotificationPrefsCard> createState() =>
      _ProfileNotificationPrefsCardState();
}

class _ProfileNotificationPrefsCardState
    extends State<ProfileNotificationPrefsCard> {
  static const _typeKeys = [
    ('comment_received', Icons.comment_rounded),
    ('friend_request', Icons.person_add_rounded),
    ('friend_accepted', Icons.people_rounded),
    ('friend_session', Icons.sports_esports_rounded),
    ('friend_online', Icons.circle_rounded),
  ];

  String _prefLabel(String key, AppLocalizations l) {
    switch (key) {
      case 'comment_received':
        return l.notifPrefCommentReceived;
      case 'friend_request':
        return l.notifPrefFriendRequest;
      case 'friend_accepted':
        return l.notifPrefFriendAccepted;
      case 'friend_session':
        return l.notifPrefFriendSession;
      case 'friend_online':
        return l.notifPrefFriendOnline;
      default:
        return key;
    }
  }

  Map<String, bool> _prefs = {};
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await NotificationApiService.getPrefs();
    if (mounted) {
      setState(() {
        _prefs = prefs;
        _loading = false;
      });
    }
  }

  Future<void> _toggle(String key, bool value) async {
    setState(() => _prefs = {..._prefs, key: value});
    setState(() => _saving = true);
    await NotificationApiService.updatePrefs({key: value});
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: DsColor.surface,
        borderRadius: DsRadius.cardR,
        border: Border.all(color: DsColor.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_saving)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: DsColor.accent,
                    ),
                  ),
                ],
              ),
            ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else
            ..._typeKeys.map((entry) {
              final (key, icon) = entry;
              final enabled = _prefs[key] ?? true;
              final l = AppLocalizations.of(context)!;
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          icon,
                          size: 16,
                          color: enabled
                              ? DsColor.accent
                              : DsColor.textDisabled,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _prefLabel(key, l),
                            style: TextStyle(
                              color: enabled ? DsColor.text : DsColor.textFaint,
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        DsSwitch(
                          value: enabled,
                          onChanged: (v) => _toggle(key, v),
                        ),
                      ],
                    ),
                  ),
                  if (key != _typeKeys.last.$1)
                    Divider(height: 1, color: DsColor.line),
                ],
              );
            }),
        ],
      ),
    );
  }
}

class ProfileLinkAccountBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const ProfileLinkAccountBtn({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return DsButton(
      label: label,
      icon: icon,
      tone: DsButtonTone.neutral,
      size: DsButtonSize.small,
      expand: true,
      onPressed: onTap,
    );
  }
}
