import '../services/social_badge.dart';
import 'dart:async';
import 'package:app_links/app_links.dart';
import 'package:material_ui/material_ui.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import '../services/navigation_controller.dart';
import '../services/locale_provider.dart';
import '../services/region_detector.dart';
import '../services/relay_service.dart';
import '../services/auth_service.dart';
import '../services/presence_service.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import '../services/push_notification_service.dart';
import '../constants/app_constants.dart';
import '../widgets/console/console_widget.dart';
import '../mobile/navigation/bottom_nav_bar.dart';
import '../mobile/navigation/info_menu.dart';
import '../mobile/navigation/app_sidebar.dart';
import '../widgets/featured_server_hero.dart';
import '../util/logger.dart';
import '../util/partners_servers.dart';
import '../util/deep_link.dart';
import '../services/partners_servers_service.dart';
import '../l10n/app_localizations.dart';
import '../services/user_service.dart';
import 'my_feedback_screen.dart';
import '../widgets/landing/landing_customize_sheet.dart';
import 'connector_screen.dart';
import 'how_to_screen.dart';
import 'support_screen.dart';
import 'server_list_screen.dart';
import 'player_lookup_screen.dart';
import 'manage_servers_screen.dart';
import 'resource_pack_screen.dart';
import 'profile_screen.dart';
import 'server_detail_screen.dart';
import 'public_profile_screen.dart';
import 'server_tracker_screen.dart';
import 'feedback_screen.dart';
import '../services/server_tracker_service.dart';
import '../services/subscription_service.dart';
import '../services/home_customization_service.dart';
import '../services/theme_service.dart';
import '../theme/app_theme.dart';
import '../services/notification_service.dart';
import '../desktop/desktop_feedback.dart';
import '../desktop/desktop_how_to.dart';
import '../desktop/desktop_manage_servers.dart';
import '../desktop/desktop_support.dart';
import '../layout/platform.dart';
import '../mobile/shell/mobile_shell.dart';
import '../desktop/shell/client_models.dart';
import '../desktop/shell/client_shortcuts.dart';
import '../desktop/shell/client_sidebar.dart';
import '../desktop/shell/client_shell.dart';
import '../desktop/shell/client_status_bar.dart';
import '../desktop/desktop_server_list.dart';
import '../desktop/desktop_status_panel.dart';
import '../widgets/components/app_toast.dart';
import '../widgets/components/swipe_back.dart';
import '../widgets/components/global_notice_banner.dart';
import '../widgets/components/update_banner.dart';
import '../widgets/onboarding/onboarding_wizard.dart';
import 'package:flutter/services.dart';

const int _pageConnector = 0;
const int _pageHome = _pageConnector;
const int _pagePartners = 1;
const int _pageManageServers = 2;
const int _pageAddEditServer = 3;
const int _pageProfile = 4;
const int _pagePlayerLookup = 5;
const int _pageServerTracker = 6;
const int _profileFriendsTab = 1;
const int _profileRequestsTab = 2;
const int _profileNotificationsTab = 3;
const int _profileSupportTab = 4;
const int _pageFeedback = 7;
const int _pageResourcePack = 8;
const int _pageHowTo = 9;
const int _pageSupport = 10;
const int _pageCustomize = 11;

class AppShell extends StatefulWidget {
  final RelaySelection? initialRelay;
  const AppShell({super.key, this.initialRelay});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  late final NavigationController navigationController;
  late final Future<List<FeaturedServer>> _partnerServersFuture;
  late final Logger logger;
  StreamSubscription? _authSub;
  StreamSubscription? _linkSub;

  final ValueNotifier<bool> _debugEnabledNotifier = ValueNotifier(false);
  final ValueNotifier<List<String>> _logsNotifier = ValueNotifier([]);
  final ScrollController _logScrollController = ScrollController();

  final TextEditingController _ipController = TextEditingController();
  final TextEditingController _portController = TextEditingController();

  final GlobalKey<ManageServersScreenState> _manageServersKey = GlobalKey();
  final GlobalKey<HomeScreenState> _connectorKey = GlobalKey();
  final GlobalKey<ProfileScreenState> _profileKey = GlobalKey();
  bool _openedFromNotification = false;
  bool _loginFromTracker = false;
  bool _loginFromRp = false;
  String? _lastSignedInUid;

  late RelaySelection _selectedRelay;
  final ValueNotifier<int> _pageIndexNotifier = ValueNotifier(_pageHome);
  HowToKind? _howToKind;
  Map<String, String>? _notice;
  Timer? _noticeTimer;
  int get _pageIndex => _pageIndexNotifier.value;
  final Set<int> _builtPages = {};

  set _pageIndex(int v) {
    _builtPages.add(v);
    _pageIndexNotifier.value = v;
  }

  int? _editingServerIndex;

  final GlobalKey<NavigatorState> _desktopNavKey = GlobalKey<NavigatorState>();
  final ValueNotifier<bool> _nestedCanPop = ValueNotifier(false);

  late final DesktopNavGuard _desktopNavGuard = DesktopNavGuard(
    () => _desktopNavKey.currentState,
    onStackChanged: _onNestedNavStackChanged,
  );

  void _onNestedNavStackChanged(bool canPop) {
    if (!mounted) return;
    _nestedCanPop.value = canPop;
  }

  NavigatorState get _contentNavigator =>
      _desktopNavKey.currentState ?? Navigator.of(context);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _selectedRelay = widget.initialRelay ?? _fallbackRelay();
    RelayService.setRelay(_selectedRelay);
    RelayService.selection.addListener(_onRelayServiceChanged);
    _partnerServersFuture = FeaturedServersService.fetchFeaturedServers();

    logger = Logger(debugEnabled: false, logCallback: (_) {});
    _initNavigationController();
    unawaited(_fetchNotice());

    _authSub = AuthService.userStream.listen((user) {
      if (user != null) {
        PresenceService.connect();
        if (_lastSignedInUid != user.uid) {
          _lastSignedInUid = user.uid;
          unawaited(PushNotificationService.onUserSignedIn());
        }
        unawaited(ServerTrackerService.instance.start(userId: user.uid));
        unawaited(SubscriptionService.instance.init(user.uid));
        _warmLikelyScreens();
      } else {
        _lastSignedInUid = null;
        PresenceService.disconnect();
        ServerTrackerService.instance.stop();
        SubscriptionService.instance.reset();
      }
    });

    PushNotificationService.init(onNotificationTap: _handleNotificationTap);
    PushNotificationService.onForegroundMessage = _onForegroundPush;
    SocialBadge.pendingRequests.addListener(_onCustomizationChanged);
    HomeCustomizationService.instance.addListener(_onCustomizationChanged);
    ThemeService.instance.addListener(_onCustomizationChanged);
    _initDeepLinks();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkOnboarding());
  }

  void _warmLikelyScreens() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.delayed(const Duration(milliseconds: 600), () {
        if (!mounted) return;
        unawaited(UserService.warmSocialInit());
      });
    });
  }

  void _checkOnboarding() {
    final svc = HomeCustomizationService.instance;
    if (!svc.isOnboardingDone) {
      showDialog(
        context: context,
        barrierDismissible: false,
        barrierColor: Colors.black87,
        builder: (_) => OnboardingWizard(
          onComplete: _goToStartPage,
          onCustomize: () {
            _goToStartPage();
            _showCustomizeSheet();
          },
        ),
      );
    } else {
      _goToStartPage();
    }
  }

  void _goToStartPage() {
    if (_openedFromNotification) return;
    _goTo(_pageConnector);
  }

  void _showCustomizeSheet() {
    _goTo(_pageCustomize);
  }

  Future<void> _fetchNotice() async {
    final notice = await NotificationService.fetchNotice();
    if (!mounted || notice == null) return;
    setState(() => _notice = notice);
    _noticeTimer?.cancel();
    _noticeTimer = Timer(const Duration(seconds: 20), () {
      if (mounted) setState(() => _notice = null);
    });
  }

  void _onCustomizationChanged() {
    if (mounted) setState(() {});
  }

  void _initDeepLinks() {
    final appLinks = AppLinks();
    appLinks.getInitialLink().then((uri) {
      if (uri != null) _handleDeepLink(uri);
    });
    _linkSub = appLinks.uriLinkStream.listen(_handleDeepLink);
  }

  static const String _linkHost = 'mccompanion.net';

  bool _isWebLink(Uri uri, String path) =>
      (uri.scheme == 'https' || uri.scheme == 'http') &&
      uri.host == _linkHost &&
      uri.path == path;

  void _handleDeepLink(Uri uri) {
    String? username;
    final invite = uri.queryParameters['invite'];
    if (uri.scheme == 'mccompanion' && uri.host == 'user') {
      username = uri.pathSegments.isNotEmpty ? uri.pathSegments.first : null;
    } else if (_isWebLink(uri, '/u')) {
      username = uri.queryParameters['name'];
    }
    if (username != null && username.isNotEmpty) {
      if (isValidDeepLinkUsername(username)) {
        _openPublicProfile(username, invite: invite);
      }
      return;
    }

    if ((uri.scheme == 'mccompanion' && uri.host == 'join') ||
        _isWebLink(uri, '/j')) {
      _openJoinLink(uri.queryParameters);
    }
  }

  /// Fills the connector with a server someone shared and shows it, so the
  /// only thing left to do is press start.
  void _openJoinLink(Map<String, String> params) {
    final ip = params['ip']?.trim();
    if (ip == null || ip.isEmpty) return;

    final port = int.tryParse(params['port'] ?? '');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _ipController.text = ip;
      _portController.text = (port != null && port > 0 && port <= 65535)
          ? port.toString()
          : '19132';
      _goTo(_pageConnector);
    });
  }

  void _openPublicProfile(String username, {String? invite}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final nav = _contentNavigator;
      nav.push(
        MaterialPageRoute(
          builder: (_) => PublicProfileScreen(
            username: username,
            inviteToken: invite,
            onGoToHome: () {
              nav.pop();
              _goTo(_pageHome);
            },
            onGoToConnector: () {
              nav.pop();
              _goTo(_pageConnector);
            },
          ),
        ),
      );
    });
  }

  void _toggleDebug() {
    _connectorKey.currentState?.toggleDebug();
  }

  void _clearLogs() {
    _logsNotifier.value = [];
  }

  Future<void> _copyLogs() async {
    final logs = _logsNotifier.value;
    if (logs.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: logs.join('\n')));
    if (!mounted) return;
    AppToast.show(
      context,
      message: AppLocalizations.of(context)!.copiedLogs(logs.length),
      icon: Icons.check_rounded,
      color: AppTheme.accent,
    );
  }

  RelaySelection _fallbackRelay() => RelaySelection.first;

  void _initNavigationController() {
    navigationController = NavigationController(
      websiteUrl: AppConstants.websiteUrl,
      discordUrl: AppConstants.discordUrl,
      appLocaleNotifier: appLocale,
      logsNotifier: _logsNotifier,
      logsScrollController: _logScrollController,
      debugEnabledNotifier: _debugEnabledNotifier,
      toggleDebugCallback: _toggleDebug,
      clearLogsCallback: _clearLogs,
      copyLogsCallback: _copyLogs,
    );
  }

  Future<T?> _showSheet<T>(Widget content) {
    if (_isDesktop) {
      return showDialog<T>(
        context: context,
        useRootNavigator: true,
        barrierColor: Colors.black.withValues(alpha: 0.45),
        builder: (_) => Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          insetPadding: const EdgeInsets.all(32),
          child: content,
        ),
      );
    }
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      enableDrag: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (_) => content,
    );
  }

  void _showHowToSheet() {
    setState(() => _howToKind = null);
    _goTo(_pageHowTo);
  }

  void _showHelpSheet() {
    _goTo(_pageSupport);
  }

  void _showInfoSheet() {
    _showSheet(
      InfoSheetContent(
        onClose: () => Navigator.of(context).pop(),
        onFeedback: () {
          Navigator.of(context).pop();
          _goTo(_pageFeedback);
        },
      ),
    );
  }

  void _showMoreSheet() {
    final loc = AppLocalizations.of(context)!;
    _showSheet(
      MoreSheetContent(
        loc: loc,
        navigationController: navigationController,
        selectedRelayIp: _selectedRelay.ip,
        onClose: () => Navigator.of(context).pop(),
        onRelayChanged: (ip) {
          Navigator.of(context).pop();
          _onRelayChanged(ip);
        },
      ),
    );
  }

  void _onForegroundPush(RemoteMessage message) {
    final type = message.data['type'];
    if (type == 'friend_request' || type == 'friend_accepted') {
      unawaited(UserService.getSocialInit(forceRefresh: true));
    }
  }

  void _handleNotificationTap(RemoteMessage message) {
    _openedFromNotification = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
      _routeNotification(message);
    });
  }

  void _routeNotification(RemoteMessage message) {
    final type = message.data['type'] as String? ?? 'unknown';
    final targetId = message.data['targetId'] ?? message.data['id'];
    switch (type) {
      case 'friend_request':
        _goToProfileTab(_profileRequestsTab);
      case 'friend_session':
        final ip = message.data['serverIp'] as String?;
        if (ip != null && ip.isNotEmpty) {
          _openJoinLink({
            'ip': ip,
            'port': '${message.data['serverPort'] ?? ''}',
          });
        } else {
          _goToProfileTab(_profileFriendsTab);
        }
      case 'friend_accepted':
      case 'friend_online':
        _goToProfileTab(_profileFriendsTab);
      case 'feedback':
      case 'feedback_status':
      case 'feedback_reply':
        if (UserService.isAdmin && type == 'feedback') {
          _goToProfileTab(_profileSupportTab);
        } else {
          _contentNavigator.push(
            MaterialPageRoute(
              builder: (_) =>
                  MyFeedbackScreen(initialTicketId: int.tryParse('$targetId')),
            ),
          );
        }
      case 'admin_feedback':
      case 'admin_support_message':
        _goToProfileTab(_profileSupportTab);
      case 'comment_received'
          when message.data['targetType'] == 'server' &&
              '${message.data['targetId'] ?? ''}'.isNotEmpty:
        _openServerPage('${message.data['targetId']}');
      case 'comment_received':
      case 'admin_report':
        _goToProfileTab(_profileNotificationsTab);
      case 'server_owner_offline'
          when '${message.data['slug'] ?? ''}'.isNotEmpty:
        _openServerPage('${message.data['slug']}');
      case 'server_online':
      case 'server_offline':
        _goTo(_pageServerTracker);
      case 'news_post':
        unawaited(PushNotificationService.openLink(message.data['url']));
      default:
        _goTo(_pageHome);
    }
  }

  void _openServerPage(String slug) {
    _contentNavigator.push(
      MaterialPageRoute<void>(
        builder: (_) => ServerDetailScreen.fromSlug(
          slug: slug,
          onPlay: (server) {
            _contentNavigator.pop();
            _ipController.text = server.host;
            _portController.text = server.port.toString();
            _goTo(_pageConnector);
          },
        ),
      ),
    );
  }

  void _goToProfileTab(int tab) {
    _goTo(_pageProfile);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _profileKey.currentState?.switchToTab(tab);
    });
  }

  void _goTo(int page) {
    _desktopNavKey.currentState?.popUntil((r) => r.isFirst);
    if (page == _pageConnector) {
      _connectorKey.currentState?.loadUserServers();
    }
    setState(() {
      _pageIndex = page;
      _topBarOffset = 0;
      _bottomBarOffset = 0;
      _bottomBarSnapping = true;
    });
  }

  void _openManageServers() => _goTo(_pageManageServers);

  void _openResourcePack() {
    if (AuthService.currentUser == null ||
        (_profileKey.currentState?.isNotRegistered ?? false)) {
      _loginFromRp = true;
      _goTo(_pageProfile);
    } else {
      _goTo(_pageResourcePack);
    }
  }

  void _openProfile() {
    _loginFromTracker = false;
    _loginFromRp = false;
    _goTo(_pageProfile);
  }

  String? get _clientActiveId => switch (_pageIndex) {
    _pageConnector || _pageManageServers || _pageAddEditServer => 'connector',
    _pageResourcePack => 'resource_pack',
    _pagePartners => 'server_list',
    _pageServerTracker => 'tracker',
    _pagePlayerLookup => 'lookup',
    _pageProfile => 'profile',
    _pageCustomize => 'settings',
    _pageHowTo || _pageSupport || _pageFeedback => 'help',
    _ => null,
  };

  List<ClientNavGroup> _clientGroups(AppLocalizations loc) => [
    ClientNavGroup(
      label: loc.navGroupPlay,
      items: [
        ClientNavItem(
          id: 'connector',
          icon: Icons.play_arrow_rounded,
          label: loc.featureLabelConnector,
          onTap: () => _goTo(_pageConnector),
        ),
        ClientNavItem(
          id: 'resource_pack',
          icon: Icons.extension_outlined,
          label: loc.rpScreenTitle,
          onTap: _openResourcePack,
        ),
      ],
    ),
    ClientNavGroup(
      label: loc.navGroupDiscover,
      items: [
        ClientNavItem(
          id: 'server_list',
          icon: Icons.dns_outlined,
          label: loc.featureLabelPartners,
          onTap: () => _goTo(_pagePartners),
        ),
        ClientNavItem(
          id: 'tracker',
          icon: Icons.monitor_heart_outlined,
          label: loc.featureLabelTracker,
          onTap: () => _goTo(_pageServerTracker),
        ),
        ClientNavItem(
          id: 'lookup',
          icon: Icons.person_search_outlined,
          label: loc.featureLabelLookup,
          onTap: () => _goTo(_pagePlayerLookup),
        ),
      ],
    ),
  ];

  List<ClientMenu> _clientMenus(AppLocalizations loc) => [
    ClientMenu(
      id: 'help',
      icon: Icons.help_outline_rounded,
      label: loc.sectionHelp,
      entries: [
        ClientMenuEntry(
          icon: Icons.lightbulb_outline_rounded,
          label: loc.howToUseMenu,
          onTap: _showHowToSheet,
        ),
        ClientMenuEntry(
          icon: Icons.support_agent_rounded,
          label: loc.support,
          onTap: () => _goTo(_pageSupport),
        ),
        ClientMenuEntry(
          icon: Icons.chat_bubble_outline_rounded,
          label: loc.feedbackTileTitle,
          onTap: () => _goTo(_pageFeedback),
        ),
        ClientMenuEntry(
          icon: Icons.discord,
          label: loc.discord,
          onTap: () => navigationController.openDiscord(context),
        ),
        ClientMenuEntry(
          icon: Icons.language_rounded,
          label: loc.website,
          onTap: () => navigationController.openWebsite(context),
        ),
        ClientMenuEntry(
          icon: Icons.info_outline_rounded,
          label: loc.info,
          onTap: _showInfoSheet,
        ),
      ],
    ),
    ClientMenu(
      id: 'settings',
      icon: Icons.settings_outlined,
      label: loc.sectionSettings,
      entries: [
        ClientMenuEntry(
          icon: Icons.tune_rounded,
          label: loc.customizeLabel,
          hint: ClientShortcuts.settingsHint,
          onTap: () => _goTo(_pageCustomize),
        ),
        ClientMenuEntry(
          icon: Icons.translate_rounded,
          label: loc.changeLanguage,
          onTap: () => navigationController.showLanguageDialog(context),
        ),
        ClientMenuEntry(
          icon: Icons.settings_ethernet_rounded,
          label: loc.relay,
          onTap: _showMoreSheet,
        ),
      ],
    ),
  ];

  ClientNavItem _clientProfile(AppLocalizations loc) => ClientNavItem(
    id: 'profile',
    icon: Icons.account_circle_outlined,
    label: loc.navProfile,
    onTap: _openProfile,
    badge: SocialBadge.pendingRequests.value,
  );

  VoidCallback _navCallbackFor(AppFeature feature) => switch (feature) {
    AppFeature.connector => () => _goTo(_pageConnector),
    AppFeature.partners => () => _goTo(_pagePartners),
    AppFeature.lookup => () => _goTo(_pagePlayerLookup),
    AppFeature.tracker => () => _goTo(_pageServerTracker),
  };

  bool _isNavFeatureActive(AppFeature feature) {
    return switch (feature) {
      AppFeature.partners => _pageIndex == _pagePartners,
      AppFeature.lookup => _pageIndex == _pagePlayerLookup,
      AppFeature.tracker => _pageIndex == _pageServerTracker,
      AppFeature.connector => _pageIndex == _pageConnector,
    };
  }

  void _openAddServer() {
    setState(() {
      _editingServerIndex = null;
      _pageIndex = _pageAddEditServer;
    });
  }

  void _openEditServer(int index) {
    setState(() {
      _editingServerIndex = index;
      _pageIndex = _pageAddEditServer;
    });
  }

  void _onRelayServiceChanged() {
    final current = RelayService.selection.value;
    if (current == null || current.ip == _selectedRelay.ip) return;
    if (mounted) setState(() => _selectedRelay = current);
  }

  void _onRelayChanged(String? ip) {
    final relay =
        RelaySelection.fromIp(ip, RelaySource.manual) ?? RelaySelection.first;
    unawaited(RelayService.setManual(relay));
    setState(() => _selectedRelay = relay);
  }

  String? get _activeNavItem {
    switch (_pageIndex) {
      case _pageConnector:
        return 'connector';
      case _pageProfile:
        return 'profile';
      case _pagePartners:
        return 'partners';
      case _pagePlayerLookup:
        return 'lookup';
      case _pageServerTracker:
        return 'tracker';
      case _pageFeedback:
        return 'feedback';
      default:
        return null;
    }
  }

  bool get _canPop => _pageIndex == _pageHome;

  void _handlePop() {
    if (tryPopNestedNavigator(_desktopNavKey.currentState)) {
      return;
    }
    if (_pageIndex == _pageAddEditServer) {
      setState(() => _pageIndex = _pageManageServers);
    } else if (_pageIndex == _pagePlayerLookup) {
      _goTo(_pageHome);
    } else if (_pageIndex == _pageServerTracker) {
      _goTo(_pageHome);
    } else if (_pageIndex == _pageResourcePack) {
      _connectorKey.currentState?.reloadResourcePackUrl();
      _goTo(_pageConnector);
    } else if (_pageIndex == _pageManageServers ||
        _pageIndex == _pagePartners) {
      _goTo(_pageConnector);
    } else if (_pageIndex != _pageHome) {
      _goTo(_pageHome);
    }
  }

  @override
  void dispose() {
    HomeCustomizationService.instance.removeListener(_onCustomizationChanged);
    ThemeService.instance.removeListener(_onCustomizationChanged);
    WidgetsBinding.instance.removeObserver(this);
    _noticeTimer?.cancel();
    RelayService.selection.removeListener(_onRelayServiceChanged);
    SocialBadge.pendingRequests.removeListener(_onCustomizationChanged);
    PushNotificationService.onForegroundMessage = null;
    PushNotificationService.detachTapHandler(_handleNotificationTap);
    _authSub?.cancel();
    _linkSub?.cancel();
    PresenceService.disconnect();
    _logScrollController.dispose();
    _logsNotifier.dispose();
    _debugEnabledNotifier.dispose();
    _ipController.dispose();
    _portController.dispose();
    _pageIndexNotifier.dispose();
    _nestedCanPop.dispose();
    navigationController.consoleOpen.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    ServerTrackerService.instance.setForeground(
      state == AppLifecycleState.resumed,
    );

    if (state == AppLifecycleState.resumed) {
      if (AuthService.currentUser != null) {
        PresenceService.reconnectIfNeeded();
        unawaited(UserService.getSocialInit(forceRefresh: true));
      }
      unawaited(RegionDetector.refreshInBackground());
    }
  }

  bool get _isDesktop => useClientLayout(context);

  Widget _buildBackground() =>
      Positioned.fill(child: ColoredBox(color: AppTheme.background));

  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  double _topBarOffset = 0;
  double _bottomBarOffset = 0;
  bool _bottomBarSnapping = false;

  bool _onPageScroll(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;
    final extent = BottomGlassSimpleNavBar.insetOf(context);
    final scrollable = notification.metrics.maxScrollExtent > extent * 2;

    if (notification is ScrollEndNotification) {
      final hidden =
          scrollable &&
          notification.metrics.pixels > 0 &&
          _bottomBarOffset > extent / 2;
      final snapped = hidden ? extent : 0.0;
      final top = scrollable ? _topBarOffset : 0.0;
      if (snapped != _bottomBarOffset ||
          top != _topBarOffset ||
          !_bottomBarSnapping) {
        setState(() {
          _topBarOffset = top;
          _bottomBarOffset = snapped;
          _bottomBarSnapping = true;
        });
      }
      return false;
    }

    if (notification is! ScrollUpdateNotification) return false;

    final delta = notification.scrollDelta ?? 0;
    if (delta == 0) return false;

    final nextTop = scrollable
        ? (_topBarOffset - delta).clamp(-AppTopBar.height, 0.0)
        : 0.0;
    final nextBottom = notification.metrics.pixels <= 0 || !scrollable
        ? 0.0
        : (_bottomBarOffset + delta).clamp(0.0, extent);
    if (nextTop != _topBarOffset ||
        nextBottom != _bottomBarOffset ||
        _bottomBarSnapping) {
      setState(() {
        _topBarOffset = nextTop;
        _bottomBarOffset = nextBottom;
        _bottomBarSnapping = false;
      });
    }
    return false;
  }

  List<AppSidebarSection> _sidebarSections() {
    final l = AppLocalizations.of(context)!;
    return [
      AppSidebarSection(
        title: l.sectionSettings,
        entries: [
          AppSidebarEntry(
            icon: const Icon(Icons.tune_rounded),
            label: l.customizeLabel,
            onTap: _showCustomizeSheet,
          ),
          AppSidebarEntry(
            icon: const Icon(Icons.translate_rounded),
            label: l.changeLanguage,
            onTap: () => navigationController.showLanguageDialog(context),
          ),
        ],
      ),
      AppSidebarSection(
        title: l.sectionHelp,
        entries: [
          AppSidebarEntry(
            icon: const Icon(Icons.lightbulb_outline_rounded),
            label: l.howToUseMenu,
            onTap: _showHowToSheet,
          ),
          AppSidebarEntry(
            icon: const Icon(Icons.help_outline_rounded),
            label: l.support,
            onTap: _showHelpSheet,
          ),
          AppSidebarEntry(
            icon: const FaIcon(FontAwesomeIcons.bug),
            label: l.feedbackTileTitle,
            onTap: () => _goTo(_pageFeedback),
          ),
        ],
      ),
      AppSidebarSection(
        title: l.sectionAdvanced,
        entries: [
          AppSidebarEntry(
            icon: const Icon(Icons.settings_ethernet_rounded),
            label: l.relay,
            onTap: _showMoreSheet,
          ),
        ],
      ),
      AppSidebarSection(
        title: l.aboutSectionLabel,
        entries: [
          AppSidebarEntry(
            icon: const Icon(Icons.language_rounded),
            label: l.website,
            onTap: () => navigationController.openWebsite(context),
          ),
          AppSidebarEntry(
            icon: const FaIcon(FontAwesomeIcons.discord),
            label: l.discord,
            onTap: () => navigationController.openDiscord(context),
          ),
          AppSidebarEntry(
            icon: const Icon(Icons.info_outline_rounded),
            label: l.info,
            onTap: _showInfoSheet,
          ),
        ],
      ),
    ];
  }

  Widget _withHero(Widget child) {
    if (_isDesktop) return child;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FeaturedServerHero(
          partnerServersFuture: _partnerServersFuture,
          ipController: _ipController,
          portController: _portController,
          onSelected: () => _goTo(_pageConnector),
        ),
        Divider(height: 1, thickness: 1, color: AppTheme.borderDim),
        Expanded(child: child),
      ],
    );
  }

  Widget _buildPageStack() {
    final pages = <Widget>[
      HomeScreen(
        key: _connectorKey,
        selectedRelay: _selectedRelay,
        onRelayChanged: _onRelayChanged,
        navigationController: navigationController,
        partnerServersFuture: _partnerServersFuture,
        onOpenPartnerServers: () => _goTo(_pagePartners),
        onOpenManageServers: _openManageServers,
        onOpenResourcePack: _openResourcePack,
        onOpenMore: () => _showMoreSheet(),
        onOpenSupport: () => _showHelpSheet(),
        onOpenHowTo: () => _showHowToSheet(),
        onOpenConsole: () => navigationController.showConsole(context),
        ipController: _ipController,
        portController: _portController,
        onBack: () => _goTo(_pageHome),
        onServerDeleted: () => _manageServersKey.currentState?.reload(),
      ),
      // The paid placements still lead this list, they are just no longer the
      // whole of it: this is the same directory the website shows.
      if (_isDesktop)
        DesktopServerListScreen(
          onPlay: (server) {
            _ipController.text = server.host;
            _portController.text = server.port.toString();
            _goTo(_pageConnector);
          },
        )
      else
        ServerListScreen(
          ipController: _ipController,
          portController: _portController,
          onBack: () => _goTo(_pageHome),
          onPlay: () => _goTo(_pageConnector),
        ),
      if (_isDesktop)
        DesktopManageServersScreen(
          listKey: _manageServersKey,
          onBack: () => _goTo(_pageConnector),
          onAddServer: _openAddServer,
          onEditServer: _openEditServer,
        )
      else
        ManageServersScreen(
          key: _manageServersKey,
          onBack: () => _goTo(_pageConnector),
          onAddServer: _openAddServer,
          onEditServer: _openEditServer,
        ),
      AddEditServerScreen(
        editingIndex: _editingServerIndex,
        onSaved: () {
          _manageServersKey.currentState?.reload();
          setState(() => _pageIndex = _pageManageServers);
        },
        onCancel: () => setState(() => _pageIndex = _pageManageServers),
      ),
      ProfileScreen(
        key: _profileKey,
        onGoToHome: () => _goTo(_pageHome),
        onGoToConnector: () => _goTo(_pageConnector),
        onOpenServer: _openServerPage,
        onLoggedIn: () {
          if (_loginFromTracker) {
            _loginFromTracker = false;
            _goTo(_pageServerTracker);
          } else if (_loginFromRp) {
            _loginFromRp = false;
            _goTo(_pageResourcePack);
          }
        },
      ),
      _withHero(PlayerLookupScreen(onBack: () => _goTo(_pageHome))),
      _withHero(
        ServerTrackerScreen(
          onBack: () => _goTo(_pageHome),
          onGoToLogin: () {
            _loginFromTracker = true;
            _goTo(_pageProfile);
          },
        ),
      ),
      if (_isDesktop)
        DesktopFeedbackScreen(
          onBack: () => _goTo(_pageHome),
          onGoToLogin: () => _goTo(_pageProfile),
        )
      else
        FeedbackScreen(
          onBack: () => _goTo(_pageHome),
          onGoToLogin: () => _goTo(_pageProfile),
        ),
      ResourcePackScreen(
        onNeedsRegistration: () {
          _loginFromRp = true;
          _goTo(_pageProfile);
          _profileKey.currentState?.recheckAuth();
        },
        onBack: () {
          _connectorKey.currentState?.reloadResourcePackUrl();
          _goTo(_pageConnector);
        },
      ),
      if (_isDesktop)
        DesktopHowToScreen(
          kind: _howToKind,
          onBack: () => _goTo(_pageConnector),
          relayName: _selectedRelay.name,
          relayIp: _selectedRelay.ip,
          userRegion: _selectedRelay.name.toLowerCase().contains('eu')
              ? 'eu'
              : 'us',
        )
      else
        HowToScreen(
          kind: _howToKind,
          onBack: () => _goTo(_pageConnector),
          relayName: _selectedRelay.name,
          relayIp: _selectedRelay.ip,
          userRegion: _selectedRelay.name.toLowerCase().contains('eu')
              ? 'eu'
              : 'us',
        ),
      if (_isDesktop)
        DesktopSupportScreen(
          onBack: () => _goTo(_pageConnector),
          onFeedback: () => _goTo(_pageFeedback),
        )
      else
        SupportScreen(
          onBack: () => _goTo(_pageConnector),
          onFeedback: () => _goTo(_pageFeedback),
        ),
      SwipeBack(
        onBack: () => _goTo(_pageConnector),
        child: LandingCustomizeSheet(
          callbackFor: _navCallbackFor,
          onClose: () => _goTo(_pageConnector),
          desktop: _isDesktop,
        ),
      ),
    ];

    return IndexedStack(
      index: _pageIndex,
      children: [
        for (var i = 0; i < pages.length; i++)
          if (i == _pageIndex || _builtPages.contains(i))
            TickerMode(enabled: i == _pageIndex, child: pages[i])
          else
            const SizedBox.shrink(),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final svc = HomeCustomizationService.instance;
    final isDesktop = _isDesktop;

    return ValueListenableBuilder<bool>(
      valueListenable: _nestedCanPop,
      builder: (_, hasNestedRoute, child) => PopScope(
        canPop: shouldAllowRootPop(
          canPopPage: _canPop,
          isDesktop: isDesktop,
          hasNestedRoute: hasNestedRoute,
        ),
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop) _handlePop();
        },
        child: child!,
      ),
      child: isDesktop
          ? _buildDesktopShell(loc, svc)
          : _buildMobileShell(loc, svc),
    );
  }

  Widget _buildMobileShell(AppLocalizations loc, HomeCustomizationService svc) {
    return MobileShell(
      background: _buildBackground(),
      scaffoldKey: _scaffoldKey,
      drawer: AppSidebar(sections: _sidebarSections()),
      bottomBar: BottomGlassSimpleNavBar(
        activeItem: _activeNavItem,
        onConnectorTap: () => _goTo(_pageConnector),
        navFarFeature: svc.navFar,
        navOuterFeature: svc.navOuter,
        navLeftFeature: svc.navLeft,
        navRightFeature: svc.navRight,
        onNavFarTap: svc.navFar != null ? _navCallbackFor(svc.navFar!) : null,
        onNavOuterTap: svc.navOuter != null
            ? _navCallbackFor(svc.navOuter!)
            : null,
        onNavLeftTap: svc.navLeft != null
            ? _navCallbackFor(svc.navLeft!)
            : null,
        onNavRightTap: svc.navRight != null
            ? _navCallbackFor(svc.navRight!)
            : null,
        navFarActive: svc.navFar != null && _isNavFeatureActive(svc.navFar!),
        navOuterActive:
            svc.navOuter != null && _isNavFeatureActive(svc.navOuter!),
        navLeftActive: svc.navLeft != null && _isNavFeatureActive(svc.navLeft!),
        navRightActive:
            svc.navRight != null && _isNavFeatureActive(svc.navRight!),
      ),
      topBarOffset: _topBarOffset,
      bottomBarOffset: _bottomBarOffset,
      animateBottomBar: _bottomBarSnapping,
      profileActive: _pageIndex == _pageProfile,
      onProfile: () {
        _loginFromTracker = false;
        _loginFromRp = false;
        _goTo(_pageProfile);
      },
      onPageScroll: _onPageScroll,
      page: _buildPageStack(),
      notice: _notice == null
          ? null
          : Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                child: GlobalNoticeBanner(
                  message: _notice!['message']!,
                  type: _notice!['type'] ?? 'info',
                  onDismiss: () {
                    _noticeTimer?.cancel();
                    setState(() => _notice = null);
                  },
                ),
              ),
            ),
      consoleOverlay: _buildConsoleOverlay(),
    );
  }

  Widget _buildConsoleOverlay() {
    return ValueListenableBuilder<bool>(
      valueListenable: navigationController.consoleOpen,
      builder: (_, open, _) {
        if (!open) return const SizedBox.shrink();
        return Positioned.fill(
          child: ValueListenableBuilder<bool>(
            valueListenable: _debugEnabledNotifier,
            builder: (_, debugEnabled, _) => ConsoleDialog(
              logsNotifier: _logsNotifier,
              scrollController: _logScrollController,
              debugEnabled: debugEnabled,
              onToggleDebug: _toggleDebug,
              onClearLogs: _clearLogs,
              onCopyLogs: _copyLogs,
              onClose: navigationController.hideConsole,
            ),
          ),
        );
      },
    );
  }

  static const double _desktopNavWidth = ClientSidebar.width;
  static const double _desktopStatusWidth = 340;
  static const double _desktopMinContentWidth = 480;

  Widget _buildDesktopShell(
    AppLocalizations loc,
    HomeCustomizationService svc,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final canDockStatus =
            constraints.maxWidth >=
            _desktopNavWidth + _desktopStatusWidth + _desktopMinContentWidth;
        return Stack(
          children: [
            _buildBackground(),
            Scaffold(
              backgroundColor: Colors.transparent,
              body: ClientShell(
                groups: _clientGroups(loc),
                menus: _clientMenus(loc),
                profile: _clientProfile(loc),
                activeId: _clientActiveId,
                onSettings: () => _goTo(_pageCustomize),
                content: Column(
                  children: [
                    const UpdateBanner(),
                    Expanded(
                      child: ClipRect(
                        child: Navigator(
                          key: _desktopNavKey,
                          observers: [_desktopNavGuard],
                          onGenerateRoute: (settings) => MaterialPageRoute(
                            settings: settings,
                            builder: (_) => ValueListenableBuilder<int>(
                              valueListenable: _pageIndexNotifier,
                              builder: (_, _, _) => _buildPageStack(),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                rightDock: ListenableBuilder(
                  listenable: _statusPanelState,
                  builder: (_, _) {
                    if (!canDockStatus ||
                        !navigationController.consoleOpen.value) {
                      return const SizedBox.shrink();
                    }
                    return _buildDesktopStatusPanel(
                      loc,
                      navigationController.broadcasting.value,
                    );
                  },
                ),
                onToggleConsole: _toggleConsole,
                onDismiss: navigationController.hideConsole,
                statusBar: ClientStatusBar(
                  broadcasting: navigationController.broadcasting,
                  consoleOpen: navigationController.consoleOpen,
                  serverName: _ipController.text.trim(),
                  onToggleConsole: _toggleConsole,
                  onStop: () => _connectorKey.currentState?.stopBroadcast(),
                ),
              ),
            ),
            if (!canDockStatus)
              ListenableBuilder(
                listenable: _statusPanelState,
                builder: (_, _) {
                  if (!navigationController.consoleOpen.value) {
                    return const SizedBox.shrink();
                  }
                  return Stack(
                    children: [
                      Positioned.fill(
                        child: GestureDetector(
                          onTap: navigationController.hideConsole,
                          child: Container(
                            color: Colors.black.withValues(alpha: 0.35),
                          ),
                        ),
                      ),
                      Positioned(
                        top: 0,
                        bottom: 0,
                        right: 0,
                        child: SafeArea(
                          child: _buildDesktopStatusPanel(
                            loc,
                            navigationController.broadcasting.value,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            if (_notice != null)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: SafeArea(
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: GlobalNoticeBanner(
                        message: _notice!['message']!,
                        type: _notice!['type'] ?? 'info',
                        onDismiss: () {
                          _noticeTimer?.cancel();
                          setState(() => _notice = null);
                        },
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  void _toggleConsole() => navigationController.consoleOpen.value
      ? navigationController.hideConsole()
      : navigationController.showConsole(context);

  late final Listenable _statusPanelState = Listenable.merge([
    navigationController.consoleOpen,
    navigationController.broadcasting,
  ]);

  Widget _buildDesktopStatusPanel(AppLocalizations loc, bool broadcasting) {
    return DesktopStatusPanel(
      broadcasting: broadcasting,
      serverName: _ipController.text.trim().isEmpty
          ? null
          : _ipController.text.trim(),
      serverAddress: _portController.text.trim().isEmpty
          ? null
          : '${_ipController.text.trim()}:${_portController.text.trim()}',
      modeLabel: loc.labelXbox,
      relayLabel: _selectedRelay.name,
      logsNotifier: _logsNotifier,
      logsScrollController: _logScrollController,
      debugEnabledNotifier: _debugEnabledNotifier,
      onToggleDebug: _toggleDebug,
      onClearLogs: _clearLogs,
      onCopyLogs: _copyLogs,
      onClose: navigationController.hideConsole,
    );
  }
}

@visibleForTesting
bool shouldAllowRootPop({
  required bool canPopPage,
  required bool isDesktop,
  required bool hasNestedRoute,
}) => canPopPage && !(isDesktop && hasNestedRoute);

@visibleForTesting
bool tryPopNestedNavigator(NavigatorState? nestedNav) {
  if (nestedNav != null && nestedNav.mounted && nestedNav.canPop()) {
    unawaited(nestedNav.maybePop());
    return true;
  }
  return false;
}

@visibleForTesting
class DesktopNavGuard extends NavigatorObserver {
  final NavigatorState? Function() navigatorOf;
  final void Function(bool canPop)? onStackChanged;

  DesktopNavGuard(this.navigatorOf, {this.onStackChanged});

  void _notifyStackChanged() {
    final callback = onStackChanged;
    if (callback == null) return;
    scheduleMicrotask(() {
      final nav = navigatorOf();
      final canPop = nav != null && nav.mounted && nav.canPop();
      callback(canPop);
    });
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _notifyStackChanged();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute == null) {
      scheduleMicrotask(() {
        final nav = navigatorOf();
        if (nav != null && nav.mounted && !nav.canPop()) {
          nav.pushNamed('/');
        }
      });
    }
    _notifyStackChanged();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _notifyStackChanged();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    _notifyStackChanged();
  }
}
