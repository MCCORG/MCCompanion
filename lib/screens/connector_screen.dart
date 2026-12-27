import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../services/session_heartbeat.dart';
import '../widgets/connection/friends_playing_strip.dart';
import '../widgets/components/swipe_back.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../l10n/app_localizations.dart';
import '../network/broadcast_manager.dart';
import '../util/local_address.dart';
import '../util/logger.dart';
import '../util/user_servers.dart';
import '../util/connector_prefs.dart';
import '../util/user_servers_storage.dart';
import '../util/partners_servers.dart';
import '../constants/app_constants.dart';
import '../theme/app_theme.dart';
import '../network/nethernet/nethernet_mode.dart';
import '../widgets/connection/connection_panel.dart';
import '../widgets/components/app_toast.dart';
import '../services/region_detector.dart';
import '../network/broadcast_mode.dart';
import '../services/navigation_controller.dart';
import '../services/review_service.dart';
import '../services/user_service.dart';
import '../services/relay_service.dart';
import '../services/server_status_service.dart';
import '../models/user_model.dart';
import '../util/bedrock_account_prefs.dart';
import '../util/howto_prefs.dart';
import '../util/resource_pack_prefs.dart';
import '../widgets/dialogs/howto_dialogs.dart';
import '../layout/bar_inset.dart';

class HomeScreen extends StatefulWidget {
  final RelaySelection selectedRelay;
  final void Function(String?) onRelayChanged;
  final NavigationController navigationController;
  final Future<List<FeaturedServer>> partnerServersFuture;
  final VoidCallback onOpenPartnerServers;
  final VoidCallback onOpenManageServers;
  final VoidCallback onOpenResourcePack;
  final VoidCallback? onOpenMore;
  final VoidCallback? onOpenSupport;
  final VoidCallback? onOpenHowTo;
  final VoidCallback? onOpenConsole;
  final VoidCallback? onBack;
  final VoidCallback? onServerDeleted;
  final TextEditingController ipController;
  final TextEditingController portController;

  const HomeScreen({
    super.key,
    required this.selectedRelay,
    required this.onRelayChanged,
    required this.navigationController,
    required this.partnerServersFuture,
    required this.onOpenPartnerServers,
    required this.onOpenManageServers,
    required this.onOpenResourcePack,
    required this.ipController,
    required this.portController,
    this.onOpenMore,
    this.onOpenSupport,
    this.onOpenHowTo,
    this.onOpenConsole,
    this.onBack,
    this.onServerDeleted,
  });

  @override
  State<HomeScreen> createState() => HomeScreenState();
}

class HomeScreenState extends State<HomeScreen> {
  late final BroadcastManager _broadcastManager;
  late final Logger logger;

  final ValueNotifier<bool> _broadcastingNotifier = ValueNotifier(false);
  late final NetherNetMode _netherNet = NetherNetMode(logger: logger);
  final ValueNotifier<List<UserServer>> _userServersNotifier = ValueNotifier(
    [],
  );

  final ScrollController _mainScrollController = ScrollController();

  ValueNotifier<List<String>> get _logsNotifier =>
      widget.navigationController.logsNotifier;
  ScrollController get _logScrollController =>
      widget.navigationController.logsScrollController;

  bool _friendsMode = false;
  List<BedrockAccount>? _cachedBedrockAccounts;
  String? _selectedBedrockXuid;
  String? _resourcePackUrl;
  String? _resourcePackName;
  bool _resourcePackEnabled = false;
  bool _rpLoading = true;

  @override
  void initState() {
    super.initState();
    _initializeComponents();
    _netherNet.onLocalNetworkBlocked = _handleLocalNetworkBlocked;
    loadUserServers();
    _loadBedrockAccounts();
    _loadResourcePackUrl();
    ResourcePackPrefs.revision.addListener(_loadResourcePackUrl);
    _broadcastingNotifier.addListener(_syncBroadcasting);
    _broadcastingNotifier.addListener(_syncHeartbeat);
  }

  void _syncHeartbeat() {
    if (_broadcastingNotifier.value) {
      SessionHeartbeat.start();
    } else {
      SessionHeartbeat.stop();
    }
  }

  void _syncBroadcasting() {
    widget.navigationController.broadcasting.value =
        _broadcastingNotifier.value;
  }

  void toggleDebug() {
    logger.debugEnabled = !logger.debugEnabled;
    widget.navigationController.debugEnabledNotifier.value =
        logger.debugEnabled;
  }

  void _initializeComponents() {
    logger = Logger(debugEnabled: false, logCallback: _log);
    _broadcastManager = BroadcastManager(logger: logger);
    _broadcastManager.onConnectionError = _handleConnectionError;
  }

  @override
  void dispose() {
    ResourcePackPrefs.revision.removeListener(_loadResourcePackUrl);
    _broadcastingNotifier.removeListener(_syncBroadcasting);
    _broadcastingNotifier.removeListener(_syncHeartbeat);
    SessionHeartbeat.stop();
    _mainScrollController.dispose();
    unawaited(_netherNet.stop());
    _broadcastingNotifier.dispose();
    _userServersNotifier.dispose();
    super.dispose();
  }

  Future<void> stopBroadcast() => _stopBroadcast();

  Future<void> loadUserServers() async {
    try {
      final servers = await UserServersStorage.loadServers();
      _userServersNotifier.value = servers;
      await _setDefaultServerIfNeeded(servers);
    } catch (e) {
      logger.error('Failed to load user servers: $e');
    }
  }

  Future<void> _setDefaultServerIfNeeded(List<UserServer> servers) async {
    if (widget.ipController.text.trim().isNotEmpty || servers.isEmpty) return;

    final preferred =
        await ConnectorPrefs.loadLastServer(servers) ??
        await UserServersStorage.loadDefaultServer(servers) ??
        servers.first;
    if (!mounted || widget.ipController.text.trim().isNotEmpty) return;

    widget.ipController.text = preferred.address;
    widget.portController.text = preferred.port.toString();
  }

  void _log(String message) {
    final current = _logsNotifier.value;
    final next = [
      if (current.length >= AppConstants.maxLogEntries)
        ...current.skip(current.length - AppConstants.maxLogEntries + 1),
      if (current.length < AppConstants.maxLogEntries) ...current,
      message,
    ];
    _logsNotifier.value = next;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_logScrollController.hasClients && mounted) {
        _logScrollController.animateTo(
          _logScrollController.position.maxScrollExtent,
          duration: AppConstants.animationDuration,
          curve: Curves.fastOutSlowIn,
        );
      }
    });
  }

  Future<void> _startBroadcast(PanelMode mode) async {
    final loc = AppLocalizations.of(context)!;
    final remoteHost = widget.ipController.text.trim();
    final remotePortParsed = int.tryParse(widget.portController.text);

    if (remoteHost.isEmpty) {
      _snack(
        loc.pleaseEnterServer,
        AppTheme.warning,
        icon: Icons.warning_amber_rounded,
      );
      return;
    }
    if (remotePortParsed == null ||
        remotePortParsed < 1 ||
        remotePortParsed > 65535) {
      _snack(
        loc.invalidPort,
        AppTheme.error,
        icon: Icons.error_outline_rounded,
      );
      return;
    }

    if (isLocalServerAddress(remoteHost)) {
      _snack(
        loc.localServerAddress,
        AppTheme.warning,
        icon: Icons.wifi_off_rounded,
      );
      return;
    }

    if (mode == PanelMode.friends) {
      await _handleFriendBotMode(mode, remoteHost, remotePortParsed, loc);
      return;
    }
    await _handleBroadcastMode(remoteHost, remotePortParsed);
  }

  Future<void> _loadResourcePackUrl() async {
    if (mounted) setState(() => _rpLoading = true);
    try {
      final enabled = await ResourcePackPrefs.isEnabled();
      final url = await ResourcePackPrefs.getUrl();
      final name = await ResourcePackPrefs.getFilename();
      if (mounted) {
        setState(() {
          _resourcePackUrl = (url != null && url.isNotEmpty) ? url : null;
          _resourcePackName = (name != null && name.isNotEmpty) ? name : null;
          _resourcePackEnabled = enabled;
          _rpLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _rpLoading = false);
    }
  }

  Future<void> _toggleResourcePack(bool enabled) async {
    setState(() => _resourcePackEnabled = enabled);
    await ResourcePackPrefs.setEnabled(enabled);
  }

  Future<void> reloadResourcePackUrl() => _loadResourcePackUrl();

  Future<void> _loadBedrockAccounts() async {
    try {
      final me = await UserService.getMe();
      if (!mounted || me == null) return;
      final savedXuid = await BedrockAccountPrefs.getSelectedXuid();
      if (!mounted) return;
      final accounts = me.bedrockAccounts;
      final validXuid = accounts.any((a) => a.xboxXuid == savedXuid)
          ? savedXuid
          : accounts.isNotEmpty
          ? accounts.first.xboxXuid
          : null;
      setState(() {
        _cachedBedrockAccounts = accounts;
        _selectedBedrockXuid = validXuid;
      });
    } catch (e) {
      debugPrint('[Connector] could not load Bedrock accounts: $e');
    }
  }

  String? _getBedrockGamertag() {
    final accounts = _cachedBedrockAccounts;
    if (accounts == null || accounts.isEmpty) return null;
    if (_selectedBedrockXuid != null) {
      final match = accounts
          .where((a) => a.xboxXuid == _selectedBedrockXuid)
          .firstOrNull;
      if (match != null) return match.xboxGamertag;
    }
    return accounts.first.xboxGamertag;
  }

  void _onBedrockAccountChanged(String xuid) {
    setState(() => _selectedBedrockXuid = xuid);
    unawaited(BedrockAccountPrefs.setSelectedXuid(xuid));
  }

  Future<void> _handleFriendBotMode(
    PanelMode mode,
    String host,
    int port,
    AppLocalizations loc,
  ) async {
    final gamertag = _getBedrockGamertag();
    final resourcePackUrl = await ResourcePackPrefs.getActiveUrl();
    final ok = await _broadcastManager.sendRelayConfigOnly(
      host,
      port,
      relayIp: widget.selectedRelay.ip,
      relayBase: widget.selectedRelay.base,
      mode: BroadcastMode.friends,
      bedrockGamertag: gamertag,
      resourcePackUrl: resourcePackUrl,
    );
    if (!ok) return;
    if (!await HowToPrefs.isAutoShowEnabled(HowToTopic.friends)) {
      _snack(loc.dataSentToServers, AppTheme.accent, icon: Icons.check_rounded);
      return;
    }
    if (!mounted) return;
    await HowToDialogs.showFriendsInstructions(
      context,
      userRegion: widget.selectedRelay.region,
    );
  }

  Future<NetherNetModeResult> _startNetherNet(String host, int port) async {
    final resourcePackUrl = await ResourcePackPrefs.getActiveUrl();
    final status = await ServerStatusService.getStatus(host, port).timeout(
      const Duration(seconds: 3),
      onTimeout: () => ServerStatus.offline,
    );
    final name = status.name;
    final relay = RelayService.active;
    final alternate = relay.alternate;

    final result = await _netherNet.start(
      serverName: name == null
          ? 'MCCompanion'
          : (name.length > 40 ? name.substring(0, 40) : name),
      remoteHost: host,
      remotePort: port,
      relayHost: relay.ip,
      fallbackRelayHost: alternate?.ip,
      onFallbackUsed: () {
        if (alternate != null) RelayService.setRelay(alternate);
      },
      playerCount: status.players ?? 0,
      maxPlayerCount: status.maxPlayers ?? 20,
      resourcePackUrl: resourcePackUrl,
    );
    if (result.started) {
      unawaited(UserService.reportPlaying(host, port));
    }
    return result;
  }

  Future<void> _handleBroadcastMode(String host, int port) async {
    logger.info('Starting MCCompanion');

    try {
      await WakelockPlus.enable();
    } catch (e) {
      logger.error('Failed to enable wakelock: $e');
    }

    final result = await _startNetherNet(host, port);
    _broadcastingNotifier.value = result.started;

    if (result.started) {
      logger.info('NetherNet discovery is live on port 7551');
      unawaited(ReviewService.instance.onSuccessfulConnection());
      return;
    }

    final failure = result.failure!;
    logger.error('NetherNet could not start: ${failure.kind.name}');
    _handleConnectionError(failure);
    try {
      await WakelockPlus.disable();
    } catch (e) {
      logger.error('Failed to disable wakelock: $e');
    }
  }

  Future<void> _stopBroadcast() async {
    await _netherNet.stop();
    _broadcastingNotifier.value = false;
    try {
      await WakelockPlus.disable();
    } catch (e) {
      logger.error('Failed to disable wakelock: $e');
    }
  }

  void _handleLocalNetworkBlocked() {
    if (!mounted) return;
    _snack(
      AppLocalizations.of(context)!.localNetworkBlocked,
      AppTheme.error,
      icon: Icons.wifi_off_rounded,
    );
  }

  void _handleConnectionError(ConnectionError error) {
    if (!mounted) return;
    final l = AppLocalizations.of(context)!;
    final message = switch (error.kind) {
      ConnectionErrorKind.blocked =>
        error.reason != null
            ? l.relayBlockedWithReason(error.reason!)
            : l.relayBlocked,
      ConnectionErrorKind.configFailed =>
        error.detail != null
            ? l.relayConfigFailedDetail(error.statusCode ?? 0, error.detail!)
            : l.relayConfigFailed(error.statusCode ?? 0),
      ConnectionErrorKind.timeout => l.relayTimeout,
      ConnectionErrorKind.unreachable => l.relayUnreachable,
      ConnectionErrorKind.hostNotFound => l.directHostNotFound(
        error.reason ?? '',
      ),
      ConnectionErrorKind.localPortBusy => l.directPortBusy,
      ConnectionErrorKind.addressNotSupported => l.directAddressNotSupported(
        error.reason ?? '',
      ),
    };
    _snack(message, AppTheme.error, icon: Icons.error_outline_rounded);
  }

  void _onUserServerSelected(UserServer server) {
    widget.ipController.text = server.address;
    widget.portController.text = server.port.toString();
    unawaited(ConnectorPrefs.saveLastServer(server));
    logger.info('Selected saved server: ${server.name}');
    _snack(
      AppLocalizations.of(context)!.selectedServer(server.name),
      AppTheme.accent,
      icon: Icons.bookmark_rounded,
    );
  }

  void _snack(String message, Color color, {IconData? icon}) {
    if (!mounted) return;
    AppToast.show(context, message: message, icon: icon, color: color);
  }

  @override
  Widget build(BuildContext context) {
    Widget content = LayoutBuilder(
      builder: (context, constraints) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: constraints.maxWidth >= 900 || constraints.maxWidth <= 700
                ? double.infinity
                : 1180,
          ),
          child: Padding(
            padding: EdgeInsets.zero,
            child: SingleChildScrollView(
              controller: _mainScrollController,
              padding: EdgeInsets.only(bottom: BarInset.of(context)),
              physics: const ClampingScrollPhysics(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FriendsPlayingStrip(
                    ipController: widget.ipController,
                    portController: widget.portController,
                  ),
                  ValueListenableBuilder<List<UserServer>>(
                    valueListenable: _userServersNotifier,
                    builder: (context, userServers, _) => ConnectionPanel(
                      availableHeight: constraints.maxHeight.isFinite
                          ? constraints.maxHeight - 12 - BarInset.of(context)
                          : null,
                      ipController: widget.ipController,
                      portController: widget.portController,
                      broadcastingNotifier: _broadcastingNotifier,
                      phaseNotifier: _netherNet.phase,
                      onStartBroadcast: _startBroadcast,
                      onStopBroadcast: _stopBroadcast,
                      savedServers: userServers,
                      onServerSelected: _onUserServerSelected,
                      onManageServers: widget.onOpenManageServers,
                      onResourcePack: widget.onOpenResourcePack,
                      resourcePackConfigured: _resourcePackUrl != null,
                      resourcePackEnabled: _resourcePackEnabled,
                      resourcePackName: _resourcePackName,
                      onResourcePackToggle: _toggleResourcePack,
                      resourcePackLoading: _rpLoading,
                      selectedRelayIp: widget.selectedRelay.ip,
                      onRelayChanged: widget.onRelayChanged,
                      friendsMode: _friendsMode,
                      onFriendsModeChanged: (value) =>
                          setState(() => _friendsMode = value),
                      navigationController: widget.navigationController,
                      partnerServersFuture: widget.partnerServersFuture,
                      onOpenPartnerServers: widget.onOpenPartnerServers,
                      bedrockAccounts: _cachedBedrockAccounts ?? [],
                      selectedBedrockXuid: _selectedBedrockXuid,
                      onBedrockAccountChanged: _onBedrockAccountChanged,
                      onDeleteServer: (index) async {
                        try {
                          await UserServersStorage.removeServer(index);
                        } catch (_) {
                          if (!context.mounted) return;
                          AppToast.show(
                            context,
                            message: AppLocalizations.of(
                              context,
                            )!.serverListSaveFailed,
                            icon: Icons.error_outline_rounded,
                            color: AppTheme.error,
                          );
                          return;
                        }
                        await loadUserServers();
                        widget.onServerDeleted?.call();
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (widget.onBack != null) {
      content = SwipeBack(onBack: widget.onBack!, child: content);
    }
    return content;
  }
}

class _NavLink extends StatefulWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _NavLink({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  State<_NavLink> createState() => _NavLinkState();
}

class _NavLinkState extends State<_NavLink> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                widget.icon,
                size: 14,
                color: _hovered ? AppTheme.accent : AppTheme.textMuted,
              ),
              const SizedBox(width: 6),
              Text(
                widget.label,
                style: TextStyle(
                  color: _hovered ? AppTheme.accent : AppTheme.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
