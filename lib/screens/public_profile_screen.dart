import '../util/share_text.dart';
import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../design/design.dart';
import '../widgets/report_user_sheet.dart';
import '../models/user_model.dart';
import '../services/user_service.dart';
import '../mobile/navigation/bottom_nav_bar.dart';
import '../widgets/components/app_toast.dart';
import '../widgets/profile/add_friend_button.dart';
import '../services/auth_service.dart';

class PublicProfileScreen extends StatefulWidget {
  final String username;
  final VoidCallback? onGoToHome;
  final VoidCallback? onGoToConnector;
  final String? inviteToken;

  const PublicProfileScreen({
    super.key,
    required this.username,
    this.onGoToHome,
    this.onGoToConnector,
    this.inviteToken,
  });

  @override
  State<PublicProfileScreen> createState() => _PublicProfileScreenState();
}

class _PublicProfileScreenState extends State<PublicProfileScreen> {
  UserModel? _user;
  bool _loading = true;
  String? _friendStatus;
  bool _actionLoading = false;
  bool _isTargetAdmin = false;
  bool _inviteUsed = false;

  @override
  void initState() {
    super.initState();
    _load().then((_) => _useInvite());
  }

  Future<void> _useInvite() async {
    final invite = widget.inviteToken;
    if (invite == null || invite.isEmpty || _inviteUsed || !mounted) return;
    if (AuthService.currentUser == null || _user == null) return;
    if (_friendStatus == 'friends' || _friendStatus == 'self') return;
    _inviteUsed = true;
    // Invite links can be opened by any app or web page, so never add a
    // friend without the user saying yes first.
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => _FriendInviteDialog(username: widget.username),
    );
    if (confirmed != true || !mounted) return;
    final error = await UserService.sendFriendRequest(
      widget.username,
      invite: invite,
    );
    if (!mounted || (error != null && error != UserService.nowFriends)) return;
    await _load();
    if (!mounted) return;
    final l = AppLocalizations.of(context)!;
    _showToast(
      _friendStatus == 'friends'
          ? l.nowFriendsWith(widget.username)
          : l.friendRequestSent,
      DsColor.success,
      Icons.check_circle_rounded,
    );
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final result = await UserService.getProfileWithFriendship(widget.username);
    if (!mounted) return;
    setState(() {
      _user = result.user;
      _friendStatus = result.friendshipStatus;
      _isTargetAdmin = result.isTargetAdmin;
      _loading = false;
    });
  }

  Future<void> _sendRequest() async {
    setState(() => _actionLoading = true);
    final error = await UserService.sendFriendRequest(widget.username);
    if (!mounted) return;
    setState(() => _actionLoading = false);
    final l = AppLocalizations.of(context)!;
    if (error == UserService.nowFriends) {
      setState(() => _friendStatus = 'friends');
      _showToast(
        l.nowFriendsWith(widget.username),
        DsColor.success,
        Icons.check_circle_rounded,
      );
    } else if (error == null) {
      setState(() => _friendStatus = 'pending_sent');
      _showToast(
        l.friendRequestSent,
        DsColor.success,
        Icons.check_circle_rounded,
      );
    } else {
      final msg = switch (error) {
        'already_friends' => l.alreadyFriendsMsg,
        'request_pending' => l.requestAlreadyPendingMsg,
        'not_found' => l.userNotFoundMsg2,
        'blocked' => l.cannotSendRequestMsg,
        _ => l.somethingWentWrong,
      };
      _showToast(msg, DsColor.danger, Icons.error_outline_rounded);
    }
  }

  Future<void> _acceptRequest() async {
    setState(() => _actionLoading = true);
    final ok = await UserService.acceptFriendRequest(widget.username);
    if (!mounted) return;
    setState(() {
      _actionLoading = false;
      if (ok) _friendStatus = 'friends';
    });
    if (ok) {
      _showToast(
        AppLocalizations.of(context)!.nowFriendsWith(widget.username),
        DsColor.success,
        Icons.check_circle_rounded,
      );
    }
  }

  Future<void> _removeFriend() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => _RemoveFriendDialog(username: widget.username),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _actionLoading = true);
    final ok = await UserService.removeFriend(widget.username);
    if (!mounted) return;
    setState(() {
      _actionLoading = false;
      if (ok) _friendStatus = 'none';
    });
  }

  void _showToast(String msg, Color color, IconData icon) {
    AppToast.show(context, message: msg, icon: icon, color: color);
  }

  void _navTo(VoidCallback? callback) {
    Navigator.of(context).popUntil((r) => r.isFirst);
    callback?.call();
  }

  void _share() {
    final url = 'https://mccompanion.net/u?name=${_user!.username}';
    final isDesktop =
        Platform.isMacOS || Platform.isWindows || Platform.isLinux;
    if (isDesktop) {
      Clipboard.setData(ClipboardData(text: url));
      _showToast(
        AppLocalizations.of(context)!.profileLinkCopied,
        DsColor.accent,
        Icons.link_rounded,
      );
    } else {
      unawaited(shareText(context, url));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: DsColor.bg,
      appBar: AppBar(
        backgroundColor: DsColor.bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: DsColor.textSoft),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          if (_user != null)
            Padding(
              padding: const EdgeInsets.only(right: DsSpace.sm),
              child: DsIconButton(
                icon: Icons.ios_share_rounded,
                tooltip: l.shareProfileTooltip,
                onPressed: _share,
              ),
            ),
        ],
      ),
      bottomNavigationBar: BottomGlassSimpleNavBar(
        activeItem: 'profile',
        onConnectorTap: () => _navTo(widget.onGoToConnector),
      ),
      body: _loading
          ? const _Spinner()
          : _user == null
          ? Center(
              child: DsEmptyState(
                icon: Icons.person_off_rounded,
                title: l.userNotFound,
              ),
            )
          : _buildProfile(l),
    );
  }

  Widget _buildProfile(AppLocalizations l) {
    final u = _user!;

    return RefreshIndicator(
      color: DsColor.accent,
      backgroundColor: DsColor.surface,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          DsSpace.gutter,
          DsSpace.sm,
          DsSpace.gutter,
          DsSpace.xxl,
        ),
        children: [
          Center(
            child: Column(
              children: [
                _Avatar(initials: u.initials, size: 76, avatarUrl: u.avatarUrl),
                const SizedBox(height: DsSpace.md),
                Text(
                  u.displayLabel,
                  style: DsType.title,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: DsSpace.xxs),
                Text('@${u.username}', style: DsType.label),
                if (_isTargetAdmin) ...[
                  const SizedBox(height: DsSpace.sm),
                  DsBadge(label: 'MCCompanion Admin', color: DsColor.accent),
                ],
              ],
            ),
          ),
          const SizedBox(height: DsSpace.xl),
          _buildFriendButton(l),
          const SizedBox(height: DsSpace.xs),
          DsButton(
            label: l.reportUser,
            icon: Icons.flag_outlined,
            tone: DsButtonTone.quiet,
            size: DsButtonSize.small,
            expand: true,
            onPressed: () => showReportUserSheet(context, u.username),
          ),
          const SizedBox(height: DsSpace.lg),
          _InfoCard(
            icon: Icons.person_rounded,
            label: l.profileSectionLabel,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ProfileRow(
                  label: l.displayNameRowLabel,
                  value: u.displayName?.isNotEmpty == true
                      ? u.displayName!
                      : '-',
                ),
                const SizedBox(height: DsSpace.sm),
                _ProfileRow(label: l.usernameRowLabel, value: '@${u.username}'),
                if (u.lastSeenAt != null && !u.appearOffline) ...[
                  const SizedBox(height: DsSpace.sm),
                  _ProfileRow(
                    label: l.lastSeenLabel,
                    value: _formatDate(u.lastSeenAt!, l),
                  ),
                ],
              ],
            ),
          ),
          if (u.bio?.isNotEmpty == true) ...[
            const SizedBox(height: DsSpace.md),
            _InfoCard(
              icon: Icons.info_outline_rounded,
              label: l.aboutSectionLabel,
              child: Text(u.bio!, style: DsType.body),
            ),
          ],
          if (u.xboxGamertag != null) ...[
            const SizedBox(height: DsSpace.md),
            _InfoCard(
              icon: Icons.sports_esports_rounded,
              iconColor: AppTheme.xboxGreen,
              label: l.xboxBedrockLabel,
              child: _AccountValue(name: u.xboxGamertag!, id: u.xboxXuid),
            ),
          ],
          if (u.javaUsername != null) ...[
            const SizedBox(height: DsSpace.md),
            _InfoCard(
              icon: Icons.videogame_asset_rounded,
              iconColor: AppTheme.javaBlue,
              label: l.playerLookupJavaEdition,
              child: _AccountValue(name: u.javaUsername!, id: u.javaUuid),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFriendButton(AppLocalizations l) {
    if (_actionLoading) {
      return DsButton(
        label: l.addFriendButton,
        onPressed: null,
        busy: true,
        expand: true,
      );
    }

    return switch (_friendStatus) {
      'friends' => DsButton(
        label: l.removeFriendButton,
        icon: Icons.person_remove_rounded,
        tone: DsButtonTone.danger,
        expand: true,
        onPressed: _removeFriend,
      ),
      'pending_sent' => DsButton(
        label: l.requestSentButton,
        icon: Icons.hourglass_top_rounded,
        tone: DsButtonTone.neutral,
        expand: true,
        onPressed: null,
      ),
      'pending_received' => DsButton(
        label: l.acceptRequestButton,
        icon: Icons.check_rounded,
        accent: DsColor.success,
        expand: true,
        onPressed: _acceptRequest,
      ),
      'self' => const SizedBox.shrink(),
      _ => DsButton(
        label: l.addFriendButton,
        icon: Icons.person_add_rounded,
        expand: true,
        onPressed: _sendRequest,
      ),
    };
  }
}

class _RemoveFriendDialog extends StatelessWidget {
  final String username;
  const _RemoveFriendDialog({required this.username});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: DsSpace.xxl),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Container(
          padding: const EdgeInsets.all(DsSpace.xl),
          decoration: BoxDecoration(
            color: DsColor.surface,
            borderRadius: DsRadius.cardR,
            border: Border.all(color: DsColor.line),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: DsColor.tint(DsColor.danger, 0.12),
                  borderRadius: DsRadius.controlR,
                ),
                child: const Icon(
                  Icons.person_remove_rounded,
                  color: DsColor.danger,
                  size: 24,
                ),
              ),
              const SizedBox(height: DsSpace.lg),
              Text(
                l.removeFriendDialogTitle,
                style: DsType.heading,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: DsSpace.sm),
              Text(
                l.removeFriendDialogBody(username),
                style: DsType.label,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: DsSpace.xl),
              Row(
                children: [
                  Expanded(
                    child: DsButton(
                      label: l.cancel,
                      tone: DsButtonTone.neutral,
                      expand: true,
                      onPressed: () => Navigator.of(context).pop(false),
                    ),
                  ),
                  const SizedBox(width: DsSpace.sm),
                  Expanded(
                    child: DsButton(
                      label: l.remove,
                      tone: DsButtonTone.danger,
                      expand: true,
                      onPressed: () => Navigator.of(context).pop(true),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FriendInviteDialog extends StatelessWidget {
  final String username;
  const _FriendInviteDialog({required this.username});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: DsSpace.xxl),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Container(
          padding: const EdgeInsets.all(DsSpace.xl),
          decoration: BoxDecoration(
            color: DsColor.surface,
            borderRadius: DsRadius.cardR,
            border: Border.all(color: DsColor.line),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: DsColor.tint(DsColor.accent, 0.12),
                  borderRadius: DsRadius.controlR,
                ),
                child: Icon(
                  Icons.person_add_rounded,
                  color: DsColor.accent,
                  size: 24,
                ),
              ),
              const SizedBox(height: DsSpace.lg),
              Text(
                l.friendInviteDialogTitle,
                style: DsType.heading,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: DsSpace.sm),
              Text(
                l.friendInviteDialogBody(username),
                style: DsType.label,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: DsSpace.xl),
              Row(
                children: [
                  Expanded(
                    child: DsButton(
                      label: l.cancel,
                      tone: DsButtonTone.neutral,
                      expand: true,
                      onPressed: () => Navigator.of(context).pop(false),
                    ),
                  ),
                  const SizedBox(width: DsSpace.sm),
                  Expanded(
                    child: DsButton(
                      label: l.friendInviteAccept,
                      expand: true,
                      onPressed: () => Navigator.of(context).pop(true),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class UserSearchScreen extends StatefulWidget {
  final VoidCallback? onGoToHome;
  final VoidCallback? onGoToConnector;

  const UserSearchScreen({super.key, this.onGoToHome, this.onGoToConnector});

  @override
  State<UserSearchScreen> createState() => _UserSearchScreenState();
}

class _UserSearchScreenState extends State<UserSearchScreen> {
  final _ctrl = TextEditingController();
  List<UserModel> _results = [];
  bool _loading = false;
  bool _searched = false;
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    final q = value.trim();
    if (q.isEmpty) {
      setState(() {
        _results = [];
        _searched = false;
        _loading = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 400), () => _search(q));
  }

  Future<void> _search([String? query]) async {
    final q = query ?? _ctrl.text.trim();
    if (q.isEmpty || !mounted) return;
    setState(() {
      _loading = true;
      _searched = true;
    });
    final results = await UserService.searchUsers(q);
    if (!mounted) return;
    setState(() {
      _results = results;
      _loading = false;
    });
  }

  void _openProfile(String username) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PublicProfileScreen(
          username: username,
          onGoToHome: widget.onGoToHome,
          onGoToConnector: widget.onGoToConnector,
        ),
      ),
    );
  }

  void _navTo(VoidCallback? callback) {
    Navigator.of(context).pop();
    callback?.call();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: DsColor.bg,
      appBar: AppBar(
        backgroundColor: DsColor.bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        titleSpacing: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: DsColor.textSoft),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(l.findUser, style: DsType.heading),
      ),
      bottomNavigationBar: BottomGlassSimpleNavBar(
        activeItem: 'profile',
        onConnectorTap: () => _navTo(widget.onGoToConnector),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              DsSpace.gutter,
              DsSpace.xs,
              DsSpace.gutter,
              DsSpace.md,
            ),
            child: DsField(
              controller: _ctrl,
              hint: l.userSearchHint,
              icon: Icons.search_rounded,
              autofocus: true,
              textInputAction: TextInputAction.search,
              onChanged: _onChanged,
              onSubmitted: (_) => _search(),
            ),
          ),
          Expanded(child: _buildResults(l)),
        ],
      ),
    );
  }

  Widget _buildResults(AppLocalizations l) {
    if (_loading) return const _Spinner();
    if (!_searched) {
      return Center(
        child: DsEmptyState(
          icon: Icons.manage_search_rounded,
          title: l.findUser,
          message: l.userSearchSub,
        ),
      );
    }
    if (_results.isEmpty) {
      return Center(
        child: DsEmptyState(
          icon: Icons.person_off_rounded,
          title: l.noUsersFound,
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(
        DsSpace.gutter,
        0,
        DsSpace.gutter,
        DsSpace.xxl,
      ),
      itemCount: _results.length,
      separatorBuilder: (_, _) => const SizedBox(height: DsSpace.sm),
      itemBuilder: (_, i) {
        final u = _results[i];
        return DsCard(
          padding: const EdgeInsets.symmetric(
            horizontal: DsSpace.md,
            vertical: DsSpace.md,
          ),
          onTap: () => _openProfile(u.username),
          child: Row(
            children: [
              _Avatar(initials: u.initials, size: 42, avatarUrl: u.avatarUrl),
              const SizedBox(width: DsSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      u.displayLabel,
                      style: DsType.bodyStrong,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text('@${u.username}', style: DsType.caption),
                    if (u.xboxGamertag != null)
                      _AccountLine(
                        icon: Icons.sports_esports_rounded,
                        color: AppTheme.xboxGreen,
                        name: u.xboxGamertag!,
                      ),
                    if (u.javaUsername != null)
                      _AccountLine(
                        icon: Icons.videogame_asset_rounded,
                        color: AppTheme.javaBlue,
                        name: u.javaUsername!,
                      ),
                  ],
                ),
              ),
              const SizedBox(width: DsSpace.sm),
              if (u.friendshipStatus != null)
                AddFriendButton(
                  username: u.username,
                  initialStatus: u.friendshipStatus!,
                )
              else
                Icon(
                  Icons.chevron_right_rounded,
                  color: DsColor.textFaint,
                  size: 20,
                ),
            ],
          ),
        );
      },
    );
  }
}

String _formatDate(String iso, AppLocalizations l) {
  try {
    final dt = DateTime.parse(iso).toLocal();
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 2) return l.justNow;
    if (diff.inMinutes < 60) return l.minutesAgo(diff.inMinutes);
    if (diff.inHours < 24) return l.hoursAgo(diff.inHours);
    if (diff.inDays < 7) return l.daysAgo(diff.inDays);
    return '${dt.day}/${dt.month}/${dt.year}';
  } catch (_) {
    return '-';
  }
}

class _Spinner extends StatelessWidget {
  const _Spinner();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SizedBox(
        width: 22,
        height: 22,
        child: CircularProgressIndicator(
          strokeWidth: 1.8,
          color: DsColor.textFaint,
        ),
      ),
    );
  }
}

class _ProfileRow extends StatelessWidget {
  final String label;
  final String value;
  const _ProfileRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 120, child: Text(label, style: DsType.caption)),
        Expanded(child: Text(value, style: DsType.body)),
      ],
    );
  }
}

class _AccountValue extends StatelessWidget {
  final String name;
  final String? id;
  const _AccountValue({required this.name, this.id});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(name, style: DsType.bodyStrong),
        if (id != null) ...[
          const SizedBox(height: DsSpace.xxs),
          SelectableText(id!, style: DsType.mono),
        ],
      ],
    );
  }
}

class _AccountLine extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String name;
  const _AccountLine({
    required this.icon,
    required this.color,
    required this.name,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: DsSpace.xxs),
      child: Row(
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: DsSpace.xs),
          Flexible(
            child: Text(
              name,
              style: DsType.caption.copyWith(color: color),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  final String initials;
  final double size;
  final String? avatarUrl;
  const _Avatar({required this.initials, required this.size, this.avatarUrl});

  @override
  Widget build(BuildContext context) {
    final hasImage = avatarUrl != null && avatarUrl!.isNotEmpty;
    final fallback = Center(
      child: Text(
        initials,
        style: TextStyle(
          color: DsColor.accent,
          fontSize: size * 0.33,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: DsColor.tint(DsColor.accent, 0.15),
        border: Border.all(color: DsColor.tint(DsColor.accent, 0.30)),
      ),
      child: ClipOval(
        child: hasImage
            ? Image.network(
                avatarUrl!,
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => fallback,
              )
            : fallback,
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  final IconData icon;
  final Color? iconColor;
  final String label;
  final Widget child;
  const _InfoCard({
    required this.icon,
    this.iconColor,
    required this.label,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return DsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: iconColor ?? DsColor.textFaint),
              const SizedBox(width: DsSpace.sm),
              Text(label, style: DsType.label),
            ],
          ),
          const SizedBox(height: DsSpace.md),
          child,
        ],
      ),
    );
  }
}
