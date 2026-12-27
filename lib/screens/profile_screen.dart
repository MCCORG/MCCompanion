import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../design/design.dart';
import '../services/auth_service.dart';
import '../services/push_notification_service.dart';
import '../services/user_service.dart';
import '../services/presence_service.dart';
import '../models/user_model.dart';
import '../widgets/components/app_toast.dart';
import '../widgets/profile/profile_auth_views.dart';
import '../widgets/profile/profile_header.dart';
import '../widgets/profile/profile_desktop_nav.dart';
import '../widgets/profile/profile_tabs.dart';
import 'support_inbox_screen.dart';
import '../widgets/profile/profile_desktop_sidebar.dart';
import '../widgets/profile/profile_notifications_tab.dart';
import '../widgets/profile/moderation_banner.dart';
import '../widgets/profile/verify_email_banner.dart';
import 'register_screen.dart';
import 'public_profile_screen.dart';

class ProfileScreen extends StatefulWidget {
  final VoidCallback? onGoToHome;
  final VoidCallback? onGoToConnector;
  final VoidCallback? onLoggedIn;
  final ValueChanged<String>? onOpenServer;
  @visibleForTesting
  final Stream<Object?>? authStream;
  @visibleForTesting
  final bool Function()? isSignedIn;
  @visibleForTesting
  final Future<SocialInit?> Function()? socialInitLoader;
  @visibleForTesting
  final VoidCallback? invalidateMe;
  const ProfileScreen({
    super.key,
    this.onGoToHome,
    this.onGoToConnector,
    this.onLoggedIn,
    this.onOpenServer,
    this.authStream,
    this.isSignedIn,
    this.socialInitLoader,
    this.invalidateMe,
  });

  @override
  State<ProfileScreen> createState() => ProfileScreenState();
}

class ProfileScreenState extends State<ProfileScreen>
    with TickerProviderStateMixin {
  late TabController _tabs;
  StreamSubscription<Object?>? _authSubscription;
  StreamSubscription<({String uid, bool online})>? _presenceSub;
  bool _checking = false;
  bool _recheck = false;

  _AuthState _authState = _AuthState.loading;
  bool _wasNotLoggedIn = false;
  bool _signedInHere = false;
  bool _registerOpen = false;
  UserModel? _me;
  List<FriendModel> _friends = [];
  List<FriendRequest> _requests = [];
  bool _loadingFriends = true;
  bool _loadingRequests = true;
  int _unreadNotifCount = 0;

  bool _isAdmin = UserService.isAdmin;
  int get _tabCount => _isAdmin ? 5 : 4;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: _tabCount, vsync: this);
    _tabs.addListener(_onTabChanged);
    _authSubscription = (widget.authStream ?? AuthService.userStream).listen(
      (_) => _checkAuth(),
    );
    _presenceSub = PresenceService.presenceStream.listen(_onPresence);
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    _presenceSub?.cancel();
    _tabs.dispose();
    super.dispose();
  }

  int? _pendingTab;

  void switchToTab(int index) {
    if (!mounted) return;
    if (index > _tabs.length - 1) {
      _pendingTab = index;
      return;
    }
    _pendingTab = null;
    _tabs.animateTo(index);
  }

  void _onPresence(({String uid, bool online}) event) {
    if (!mounted) return;
    final idx = _friends.indexWhere((f) => f.firebaseUid == event.uid);
    if (idx == -1) return;
    final f = _friends[idx];
    final updated = FriendModel(
      firebaseUid: f.firebaseUid,
      username: f.username,
      displayName: f.displayName,
      avatarUrl: f.avatarUrl,
      online: event.online || f.session != null,
      session: f.session,
      lastSeenAt: f.lastSeenAt,
    );
    setState(() {
      _friends = List.of(_friends)..[idx] = updated;
    });
  }

  void recheckAuth() {
    (widget.invalidateMe ?? UserService.invalidateMe)();
    _checkAuth();
  }

  void _retryLoad() {
    setState(() => _authState = _AuthState.loading);
    recheckAuth();
  }

  bool get isNotRegistered => _authState == _AuthState.notRegistered;

  Future<void> _checkAuth() async {
    if (_checking) {
      _recheck = true;
      return;
    }
    _checking = true;
    _recheck = false;
    try {
      await _runCheckAuth();
    } finally {
      _checking = false;
    }
    if (_recheck && mounted) unawaited(_checkAuth());
  }

  Future<void> _runCheckAuth() async {
    final signedIn =
        widget.isSignedIn?.call() ?? (AuthService.currentUser != null);
    if (!signedIn) {
      if (mounted) {
        _wasNotLoggedIn = true;
        _signedInHere = true;
        setState(() => _authState = _AuthState.notLoggedIn);
      }
      return;
    }

    final init = await (widget.socialInitLoader ?? UserService.getSocialInit)();
    if (!mounted) return;

    if (init == null) {
      if (!_recheck) {
        setState(() => _authState = _AuthState.loadError);
      }
      return;
    }

    if (init.user == null) {
      _wasNotLoggedIn = true;
      setState(() => _authState = _AuthState.notRegistered);
      if (_signedInHere) {
        _signedInHere = false;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && isNotRegistered) _openRegister();
        });
      }
      return;
    }
    _signedInHere = false;

    final justLoggedIn = _wasNotLoggedIn;
    _wasNotLoggedIn = false;
    setState(() {
      _me = init.user;
      _friends = _withPresence(init.friends);
      _requests = init.friendRequests;
      _unreadNotifCount = init.unreadNotifCount;
      _authState = _AuthState.loggedIn;
      _loadingFriends = false;
      _loadingRequests = false;
    });
    _syncAdminTab();
    if (justLoggedIn) widget.onLoggedIn?.call();
  }

  Future<void> _fetchMe() async {
    final me = await UserService.getMe();
    if (!mounted) return;
    setState(() => _me = me);
    _syncAdminTab();
  }

  void _syncAdminTab() {
    if (_isAdmin == UserService.isAdmin) return;
    setState(() => _isAdmin = UserService.isAdmin);
  }

  void _onTabChanged() {
    if (mounted && !_tabs.indexIsChanging) setState(() {});
  }

  void _ensureTabController() {
    if (_tabs.length == _tabCount) return;
    final previous = _tabs;
    final wanted = _pendingTab;
    _tabs = TabController(
      length: _tabCount,
      vsync: this,
      initialIndex: (wanted ?? previous.index).clamp(0, _tabCount - 1),
    );
    _tabs.addListener(_onTabChanged);
    previous.removeListener(_onTabChanged);
    if (wanted != null && wanted <= _tabCount - 1) _pendingTab = null;
    WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
  }

  List<FriendModel> _withPresence(List<FriendModel> friends) => [
    for (final f in friends)
      if (!f.online && PresenceService.isOnline(f.firebaseUid) == true)
        FriendModel(
          firebaseUid: f.firebaseUid,
          username: f.username,
          displayName: f.displayName,
          avatarUrl: f.avatarUrl,
          online: true,
          session: f.session,
          lastSeenAt: f.lastSeenAt,
        )
      else
        f,
  ];

  Future<void> _fetchFriends() async {
    final friends = _withPresence(await UserService.getFriends());
    if (mounted) {
      setState(() {
        _friends = friends;
        _loadingFriends = false;
      });
    }
  }

  Future<void> _fetchRequests() async {
    final requests = await UserService.getFriendRequests();
    if (mounted) {
      setState(() {
        _requests = requests;
        _loadingRequests = false;
      });
    }
  }

  void _openRegister() {
    if (_registerOpen) return;
    _registerOpen = true;
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (_) => RegisterScreen(
              onRegistered: () {
                Navigator.of(context).pop();
                _checkAuth();
              },
            ),
          ),
        )
        .whenComplete(() => _registerOpen = false);
  }

  @override
  Widget build(BuildContext context) {
    _ensureTabController();

    if (_authState == _AuthState.loading) {
      return Center(
        child: CircularProgressIndicator(
          color: AppTheme.accent,
          strokeWidth: 2,
        ),
      );
    }

    if (_authState == _AuthState.notLoggedIn) {
      return const ProfileNotLoggedInView();
    }

    if (_authState == _AuthState.notRegistered) {
      return ProfileNotRegisteredView(onRegister: _openRegister);
    }

    if (_authState == _AuthState.loadError) {
      return ProfileLoadErrorView(onRetry: _retryLoad);
    }

    return Column(
      children: [
        ModerationBanner(status: UserService.moderation),
        const VerifyEmailBanner(),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isDesktop = constraints.maxWidth > 700;
              return isDesktop
                  ? _buildDesktopLayout(context)
                  : _buildMobileLayout(context);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildTabBar(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: DsColor.line)),
      ),
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (rect) => const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Colors.white, Colors.white, Colors.transparent],
          stops: [0, 0.92, 1],
        ).createShader(rect),
        child: TabBar(
          controller: _tabs,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          indicatorColor: DsColor.accent,
          indicatorWeight: 2,
          indicatorSize: TabBarIndicatorSize.label,
          dividerColor: Colors.transparent,
          labelColor: DsColor.accent,
          unselectedLabelColor: DsColor.textFaint,
          labelStyle: DsType.label.copyWith(fontWeight: FontWeight.w600),
          unselectedLabelStyle: DsType.label,
          tabs: [
            Tab(text: l.navProfile),
            Tab(text: l.labelFriends),
            Tab(text: _badgeLabel(l.notifPrefFriendRequest, _requests.length)),
            Tab(text: _badgeLabel(l.sectionNotifications, _unreadNotifCount)),
            if (_isAdmin) Tab(text: l.support),
          ],
        ),
      ),
    );
  }

  String _badgeLabel(String label, int count) =>
      count > 0 ? '$label  ${count > 99 ? '99+' : count}' : label;

  Widget _buildTabContent() {
    return TabBarView(
      controller: _tabs,
      children: [
        ProfileTab(
          me: _me,
          onRefresh: () async => _fetchMe(),
          onSignOut: () async {
            await PushNotificationService.onUserSigningOut();
            await AuthService.signOut();
          },
          onDeleteAccount: _deleteAccount,
        ),
        ProfileFriendsTab(
          friends: _friends,
          loading: _loadingFriends,
          onRefresh: _fetchFriends,
          onRemove: _removeFriend,
          onGoToHome: widget.onGoToHome,
          onGoToConnector: widget.onGoToConnector,
        ),
        ProfileRequestsTab(
          requests: _requests,
          loading: _loadingRequests,
          onRefresh: _fetchRequests,
          onAccept: _acceptRequest,
          onDecline: _declineRequest,
        ),
        ProfileNotificationsTab(
          onCountChanged: (count) {
            if (mounted) setState(() => _unreadNotifCount = count);
          },
          onOpen: (notification) {
            switch (notification.type) {
              case 'friend_request':
                _tabs.animateTo(2);
              case 'friend_accepted':
                _tabs.animateTo(1);
              case 'comment_received':
                final slug = notification.targetId;
                if (notification.targetType == 'server' &&
                    slug != null &&
                    slug.isNotEmpty) {
                  widget.onOpenServer?.call(slug);
                }
            }
          },
        ),
        if (_isAdmin) const SupportInboxScreen(embedded: true),
      ],
    );
  }

  Widget _buildMobileLayout(BuildContext context) {
    return Column(
      children: [
        ProfileHeader(
          me: _me,
          onAddFriend: _showAddFriendDialog,
          onGoToHome: widget.onGoToHome,
          onGoToConnector: widget.onGoToConnector,
        ),
        _buildTabBar(context),
        Expanded(child: _buildTabContent()),
      ],
    );
  }

  Widget _buildDesktopNav(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return AnimatedBuilder(
      animation: _tabs,
      builder: (_, _) => ProfileDesktopNav(
        selected: _tabs.index,
        onSelect: (i) => _tabs.animateTo(i),
        items: [
          ProfileDesktopNavItem(
            icon: Icons.person_rounded,
            label: l.navProfile,
          ),
          ProfileDesktopNavItem(
            icon: Icons.group_rounded,
            label: l.labelFriends,
          ),
          ProfileDesktopNavItem(
            icon: Icons.person_add_alt_1_rounded,
            label: l.notifPrefFriendRequest,
            badge: _requests.length,
          ),
          ProfileDesktopNavItem(
            icon: Icons.notifications_rounded,
            label: l.sectionNotifications,
            badge: _unreadNotifCount,
          ),
          if (_isAdmin)
            ProfileDesktopNavItem(
              icon: Icons.support_agent_rounded,
              label: l.support,
            ),
        ],
      ),
    );
  }

  Widget _buildDesktopLayout(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 280,
          child: ProfileDesktopSidebar(
            me: _me,
            onAddFriend: _showAddFriendDialog,
            onGoToHome: widget.onGoToHome,
            onGoToConnector: widget.onGoToConnector,
            nav: _buildDesktopNav(context),
          ),
        ),
        VerticalDivider(width: 1, color: AppTheme.borderGray),
        Expanded(child: _buildTabContent()),
      ],
    );
  }

  void _showAddFriendDialog() {
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (_) => UserSearchScreen(
              onGoToHome: widget.onGoToHome,
              onGoToConnector: widget.onGoToConnector,
            ),
          ),
        )
        .then((_) => _fetchRequests());
  }

  Future<void> _acceptRequest(FriendRequest req) async {
    final ok = await UserService.acceptFriendRequest(req.requesterUsername);
    if (!mounted) return;
    if (ok) {
      AppToast.show(
        context,
        message: AppLocalizations.of(context)!
            .friendRequestAccepted(req.requesterUsername),
        icon: Icons.check_circle_rounded,
        color: AppTheme.success,
      );
      await Future.wait([_fetchFriends(), _fetchRequests()]);
    }
  }

  Future<void> _declineRequest(FriendRequest req) async {
    final ok = await UserService.removeFriend(req.requesterUsername);
    if (!mounted) return;
    if (ok) {
      AppToast.show(
        context,
        message: AppLocalizations.of(context)!
            .requestDeclined(req.requesterUsername),
        icon: Icons.close_rounded,
        color: AppTheme.textMuted,
      );
      await _fetchRequests();
    }
  }

  Future<void> _deleteAccount() async {
    final l = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surfaceRaised,
        title: Text(l.deleteAccountTitle),
        content: Text(
          l.deleteAccountBody,
          style: TextStyle(color: AppTheme.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l.cancel),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.error),
            child: Text(l.deletePermanently),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final ok = await UserService.deleteAccount();
    if (!mounted) return;
    if (!ok) {
      AppToast.show(
        context,
        message: l.couldNotDeleteAccount,
        icon: Icons.error_outline_rounded,
        color: AppTheme.error,
      );
      return;
    }

    try {
      await AuthService.currentUser?.delete();
    } catch (_) {
      if (mounted) {
        AppToast.show(
          context,
          message: l.couldNotDeleteAccount,
          icon: Icons.error_outline_rounded,
          color: AppTheme.error,
        );
      }
      await AuthService.signOut();
    }
  }

  Future<void> _removeFriend(FriendModel friend) async {
    final l = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surfaceRaised,
        title: Text(l.removeFriendTitle),
        content: Text(
          l.removeFriendConfirm(friend.username),
          style: TextStyle(color: AppTheme.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l.cancel),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.error),
            child: Text(l.remove),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final ok = await UserService.removeFriend(friend.username);
    if (!mounted) return;
    if (ok) {
      AppToast.show(
        context,
        message: l.friendRemoved(friend.username),
        icon: Icons.person_remove_rounded,
        color: AppTheme.textMuted,
      );
      await _fetchFriends();
    }
  }
}

enum _AuthState { loading, notLoggedIn, notRegistered, loadError, loggedIn }
