import 'dart:async';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import '../services/theme_service.dart';
import '../l10n/app_localizations.dart';
import '../models/tracked_server_model.dart';
import '../services/auth_service.dart';
import '../services/server_tracker_service.dart';
import '../services/subscription_service.dart';
import '../services/tracker_api_service.dart';
import '../theme/app_theme.dart';
import '../design/design.dart';
import '../layout/platform.dart';
import '../widgets/tracker_history_chart.dart';
import '../theme/app_tokens.dart';
import '../widgets/components/app_toast.dart';
import '../widgets/components/swipe_back.dart';
import '../widgets/tracked_server_card.dart';
import 'paywall_screen.dart';
import '../layout/bar_inset.dart';

class ServerTrackerScreen extends StatefulWidget {
  final VoidCallback onBack;
  final VoidCallback? onGoToLogin;

  const ServerTrackerScreen({
    super.key,
    required this.onBack,
    this.onGoToLogin,
  });

  @override
  State<ServerTrackerScreen> createState() => _ServerTrackerScreenState();
}

class _ServerTrackerScreenState extends State<ServerTrackerScreen> {
  bool get _supportsInAppUpgrade => SubscriptionService.supportsSubscriptions;
  StreamSubscription<List<TrackedServer>>? _sub;
  StreamSubscription<TrackerSlots?>? _slotsSub;
  StreamSubscription? _authSub;

  List<TrackedServer> _servers = [];
  TrackerSlots? _slots;
  bool _loading = true;
  bool _isLoggedIn = false;
  bool _refreshing = false;
  String? _userId;
  Timer? _tickTimer;

  @override
  void initState() {
    super.initState();
    _startTicker();
    _authSub = AuthService.userStream.listen((_) => _checkAuth());
    ThemeService.instance.addListener(_onTheme);
  }

  void _startTicker() {
    _tickTimer?.cancel();
    _tickTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _manualRefresh() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    await ServerTrackerService.instance.refresh();
    if (!mounted) return;
    setState(() => _refreshing = false);
  }

  void _checkAuth() {
    final user = AuthService.currentUser;
    final userId = user?.uid;
    if (_userId != userId) {
      _userId = userId;
      _servers = [];
      _slots = null;
      _selectedId = null;
      _loading = user != null;
    }
    _isLoggedIn = user != null;
    if (userId != null) {
      _startListening(userId);
    } else {
      _sub?.cancel();
      _slotsSub?.cancel();
      _sub = null;
      _slotsSub = null;
      _loading = false;
    }
    if (mounted) setState(() {});
  }

  void _startListening(String userId) {
    // _checkAuth can fire again on any auth change, and without this the old
    // subscriptions stayed alive and setState ran once per past sign in.
    _sub?.cancel();
    _slotsSub?.cancel();
    final service = ServerTrackerService.instance;
    _sub = service.serversStream.listen((servers) {
      if (mounted && service.userId == userId) {
        setState(() {
          _servers = servers;
          _loading = service.slots == null;
        });
      }
    });
    _slotsSub = service.slotsStream.listen((slots) {
      if (mounted && service.userId == userId) setState(() => _slots = slots);
    });
    if (service.userId == userId) {
      _servers = service.servers;
      _slots = service.slots;
      _loading = _slots == null;
    } else {
      _servers = [];
      _slots = null;
      _loading = true;
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _slotsSub?.cancel();
    _authSub?.cancel();
    _tickTimer?.cancel();
    ThemeService.instance.removeListener(_onTheme);
    super.dispose();
  }

  void _onTheme() {
    if (mounted) setState(() {});
  }

  Future<void> _deleteServer(TrackedServer server) async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.65),
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTheme.surfaceRaised,
        title: Text(
          AppLocalizations.of(context)!.removeServerTitle,
          style: TextStyle(
            color: AppTheme.textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        content: Text(
          AppLocalizations.of(context)!.removeServerConfirm(server.name),
          style: TextStyle(color: AppTheme.textMuted, fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(
              AppLocalizations.of(context)!.cancel,
              style: TextStyle(color: AppTheme.textMuted),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              AppLocalizations.of(context)!.delete,
              style: const TextStyle(
                color: AppTheme.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final ok = await TrackerApiService.deleteServer(server.id);
    if (!mounted) return;
    if (ok) {
      AppToast.show(
        context,
        message: AppLocalizations.of(context)!.serverRemoved(server.name),
      );
      await ServerTrackerService.instance.refresh();
    } else {
      AppToast.show(
        context,
        message: AppLocalizations.of(context)!.removeServerFailed,
        color: AppTheme.error,
      );
    }
  }

  void _openPaywall() {
    if (!_supportsInAppUpgrade) {
      if (Platform.isWindows) {
        AppToast.show(
          context,
          message: AppLocalizations.of(context)!.upgradeWindowsHint,
          icon: Icons.open_in_new_rounded,
          color: AppTheme.accent,
        );
      }
      return;
    }
    Future<void> onSuccess() async {
      await Future.delayed(const Duration(seconds: 2));
      await ServerTrackerService.instance.refresh();
    }

    if (useClientLayout(context)) {
      showDialog<void>(
        context: context,
        useRootNavigator: true,
        barrierColor: Colors.black.withValues(alpha: 0.45),
        builder: (_) => Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          insetPadding: const EdgeInsets.all(32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 780, maxHeight: 560),
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: DsColor.line),
              ),
              child: PaywallScreen(onSuccess: onSuccess),
            ),
          ),
        ),
      );
      return;
    }
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => PaywallScreen(onSuccess: onSuccess),
      ),
    );
  }

  void _openAddSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AddServerSheet(
        onAdded: () => ServerTrackerService.instance.refresh(),
      ),
    );
  }

  Widget _card(
    TrackedServer server, {
    bool row = false,
    bool selected = false,
    VoidCallback? onTap,
  }) => TrackedServerCard(
    row: row,
    selected: selected,
    onTap: onTap,
    server: server,
    onDelete: () => _deleteServer(server),
    onUpdated: (updated) {
      setState(() {
        _servers = [
          for (final s in _servers)
            if (s.id == updated.id) updated else s,
        ];
      });
    },
  );

  String? _selectedId;

  Widget _statTile(String label, String value) => Expanded(
    child: DsCard(
      padding: const EdgeInsets.symmetric(
        horizontal: DsSpace.lg,
        vertical: DsSpace.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: DsType.caption),
          const SizedBox(height: DsSpace.xxs),
          Text(value, style: DsType.title),
        ],
      ),
    ),
  );

  Widget _kv(String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: DsSpace.sm),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 90, child: Text(label, style: DsType.caption)),
        Expanded(child: Text(value, style: DsType.label)),
      ],
    ),
  );

  Widget _detail(AppLocalizations l, TrackedServer s) {
    final isJava = s.platform == 'java';
    final players = s.players != null && s.maxPlayers != null
        ? '${s.players} / ${s.maxPlayers}'
        : '-';
    final online = s.lastStatus == 'online';
    return Padding(
      padding: const EdgeInsets.all(DsSpace.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(s.name, style: DsType.title)),
              DsBadge(
                label: online ? l.statusOnline : l.statusOffline,
                color: online ? DsColor.success : DsColor.textFaint,
              ),
            ],
          ),
          const SizedBox(height: DsSpace.lg),
          _kv(l.ipAddressFieldLabel, '${s.ip}:${s.port}'),
          _kv(l.platformLabel, isJava ? l.labelJava : l.bedrockLabel),
          _kv(
            l.statusLabel,
            s.lastStatus == 'online' ? l.statusOnline : l.statusOffline,
          ),
          _kv(l.serverStatPlayers, players),
          if (s.version != null) _kv(l.versionLabel, s.version!),
          if (s.gameMode != null) _kv(l.modeLabel, s.gameMode!),
          const SizedBox(height: DsSpace.md),
          TrackerHistoryChart(serverId: s.id),
          const SizedBox(height: DsSpace.xl),
          DsButton(
            label: l.remove,
            icon: Icons.delete_outline_rounded,
            tone: DsButtonTone.danger,
            size: DsButtonSize.small,
            expand: true,
            onPressed: () => _deleteServer(s),
          ),
        ],
      ),
    );
  }

  Widget _desktopBody(AppLocalizations l, double width) {
    final online = _servers.where((s) => s.lastStatus == 'online').length;
    final players = _servers
        .where((s) => s.lastStatus == 'online')
        .fold<int>(0, (sum, s) => sum + (s.players ?? 0));
    final selected = _servers.firstWhere(
      (s) => s.id == _selectedId,
      orElse: () => _servers.first,
    );
    final showDetail = width >= 1000;
    final list = Padding(
      padding: const EdgeInsets.fromLTRB(DsSpace.xl, 0, DsSpace.xl, 0),
      child: Column(
        children: [
          Row(
            children: [
              _statTile(l.serversSection, '${_servers.length}'),
              const SizedBox(width: DsSpace.md),
              _statTile(l.statusOnline, '$online / ${_servers.length}'),
              const SizedBox(width: DsSpace.md),
              _statTile(l.serverStatPlayers, '$players'),
            ],
          ),
          const SizedBox(height: DsSpace.lg),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: DsSpace.xl),
              child: Column(
                children: [
                  for (final server in _servers)
                    _card(
                      server,
                      row: true,
                      selected: server.id == selected.id,
                      onTap: () => setState(() => _selectedId = server.id),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    if (!showDetail) return list;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: list),
        Container(
          width: 380,
          decoration: BoxDecoration(
            color: DsColor.surfaceQuiet,
            border: Border(left: BorderSide(color: DsColor.line)),
          ),
          child: SingleChildScrollView(child: _detail(l, selected)),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return SwipeBack(
      onBack: widget.onBack,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth > 700;
          Widget content = Column(
            children: [
              DsHeader(
                title: AppLocalizations.of(context)!.serverTrackerTitle,
                subtitle: _isLoggedIn && _slots != null
                    ? AppLocalizations.of(
                        context,
                      )!.paywallSlotLabel('${_slots!.used}/${_slots!.total}')
                    : null,
                actions: [
                  if (_isLoggedIn &&
                      !_loading &&
                      _servers.isNotEmpty &&
                      useClientLayout(context))
                    DsIconButton(
                      icon: Icons.refresh_rounded,
                      size: 36,
                      onPressed: _refreshing ? null : _manualRefresh,
                      tooltip: AppLocalizations.of(context)!.refreshStatus,
                    ),
                  if (_isLoggedIn)
                    DsIconButton(
                      icon: Icons.add_rounded,
                      size: 36,
                      color: DsColor.accent,
                      onPressed:
                          _slots != null &&
                              _slots!.remaining == 0 &&
                              _supportsInAppUpgrade
                          ? _openPaywall
                          : _openAddSheet,
                    ),
                ],
              ),

              if (_slots != null &&
                  _slots!.remaining == 0 &&
                  !_loading &&
                  _isLoggedIn &&
                  _supportsInAppUpgrade)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    DsSpace.gutter,
                    0,
                    DsSpace.gutter,
                    DsSpace.md,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.lock_outline_rounded,
                        color: DsColor.warning,
                        size: 15,
                      ),
                      const SizedBox(width: DsSpace.sm),
                      Expanded(
                        child: Text(
                          AppLocalizations.of(context)!.trackerLimitReached,
                          style: DsType.caption.copyWith(
                            color: DsColor.warning,
                          ),
                        ),
                      ),
                      DsButton(
                        label: AppLocalizations.of(context)!.upgradeButton,
                        icon: Icons.arrow_upward_rounded,
                        tone: DsButtonTone.quiet,
                        size: DsButtonSize.small,
                        onPressed: _openPaywall,
                      ),
                    ],
                  ),
                ),

              Expanded(
                child: !_isLoggedIn
                    ? _NotLoggedIn(onLogin: widget.onGoToLogin)
                    : _loading
                    ? Center(
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.8,
                            color: DsColor.textFaint,
                          ),
                        ),
                      )
                    : _servers.isEmpty
                    ? _EmptyState(onAdd: _openAddSheet)
                    : RefreshIndicator(
                        color: AppTheme.brand,
                        onRefresh: ServerTrackerService.instance.refresh,
                        child: useClientLayout(context) && isWide
                            ? _desktopBody(
                                AppLocalizations.of(context)!,
                                constraints.maxWidth,
                              )
                            : ListView.builder(
                                padding: EdgeInsets.fromLTRB(
                                  DsSpace.gutter,
                                  DsSpace.xs,
                                  DsSpace.gutter,
                                  DsSpace.xxxl + BarInset.of(context),
                                ),
                                itemCount: _servers.length,
                                itemBuilder: (_, i) => _card(_servers[i]),
                              ),
                      ),
              ),
            ],
          );
          if (isWide && !useClientLayout(context)) {
            content = Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 900),
                child: content,
              ),
            );
          }
          return content;
        },
      ),
    );
  }
}

class _NotLoggedIn extends StatelessWidget {
  final VoidCallback? onLogin;
  const _NotLoggedIn({this.onLogin});

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    return Center(
      child: DsEmptyState(
        icon: Icons.lock_outline_rounded,
        title: loc.trackerSignInRequired,
        message: loc.trackerSignInSubtitle,
        action: onLogin == null
            ? null
            : DsButton(
                label: loc.signIn,
                icon: Icons.login_rounded,
                onPressed: onLogin,
              ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final VoidCallback onAdd;
  const _EmptyState({required this.onAdd});

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    return Center(
      child: DsEmptyState(
        icon: Icons.radar_rounded,
        title: loc.noServersTracked,
        message: loc.trackerEmptySubtitle,
        action: DsButton(
          label: loc.addServer,
          icon: Icons.add_rounded,
          tone: DsButtonTone.neutral,
          size: DsButtonSize.small,
          onPressed: onAdd,
        ),
      ),
    );
  }
}

class _AddServerSheet extends StatefulWidget {
  final VoidCallback onAdded;
  const _AddServerSheet({required this.onAdded});

  @override
  State<_AddServerSheet> createState() => _AddServerSheetState();
}

class _AddServerSheetState extends State<_AddServerSheet> {
  final _nameCtrl = TextEditingController();
  final _ipCtrl = TextEditingController();
  final _portCtrl = TextEditingController(text: '19132');
  String _platform = 'bedrock';
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _ipCtrl.dispose();
    _portCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    final ip = _ipCtrl.text.trim();
    final port = int.tryParse(_portCtrl.text.trim()) ?? 0;

    if (name.isEmpty || ip.isEmpty || port <= 0) {
      setState(() => _error = AppLocalizations.of(context)!.fillAllFields);
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    final result = await TrackerApiService.addServer(
      name: name,
      ip: ip,
      port: port,
      platform: _platform,
    );

    if (!mounted) return;

    if (result.server != null) {
      widget.onAdded();
      Navigator.of(context).pop();
      AppToast.show(
        context,
        message: AppLocalizations.of(context)!.serverAdded(name),
      );
    } else {
      setState(() {
        _saving = false;
        _error = result.error == 'no_slots'
            ? (SubscriptionService.supportsSubscriptions
                  ? AppLocalizations.of(context)!.slotUsedUpgrade
                  : AppLocalizations.of(context)!.trackerLimitReached)
            : AppLocalizations.of(context)!.addServerFailed;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                AppLocalizations.of(context)!.addServer,
                style: TextStyle(
                  color: AppTheme.textPrimary,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              IconButton(
                icon: Icon(Icons.close_rounded, color: AppTheme.textMuted),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _Field(
            label: AppLocalizations.of(context)!.serverNameLabel,
            controller: _nameCtrl,
            hint: AppLocalizations.of(context)!.serverNameExampleHint,
          ),
          const SizedBox(height: 12),
          _Field(
            label: AppLocalizations.of(context)!.ipAddressLabel,
            controller: _ipCtrl,
            hint: AppLocalizations.of(context)!.serverAddressExampleHint,
          ),
          const SizedBox(height: 12),
          _Field(
            label: AppLocalizations.of(context)!.portLabel,
            controller: _portCtrl,
            hint: '19132',
            keyboard: TextInputType.number,
          ),
          const SizedBox(height: 12),
          Text(
            AppLocalizations.of(context)!.platformLabel,
            style: TextStyle(
              color: AppTheme.textMuted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              _PlatformChip(
                label: AppLocalizations.of(context)!.bedrockLabel,
                value: 'bedrock',
                selected: _platform,
                onTap: (v) => setState(() => _platform = v),
              ),
              const SizedBox(width: 8),
              _PlatformChip(
                label: AppLocalizations.of(context)!.labelJava,
                value: 'java',
                selected: _platform,
                onTap: (v) => setState(() => _platform = v),
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: const TextStyle(color: AppTheme.error, fontSize: 13),
            ),
          ],
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.brand,
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.black,
                      ),
                    )
                  : Text(
                      AppLocalizations.of(context)!.addLabel,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Field extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final String hint;
  final TextInputType keyboard;
  const _Field({
    required this.label,
    required this.controller,
    required this.hint,
    this.keyboard = TextInputType.text,
  });

  @override
  Widget build(BuildContext context) {
    return DsField(
      controller: controller,
      label: label,
      hint: hint,
      keyboardType: keyboard,
    );
  }
}

class _PlatformChip extends StatelessWidget {
  final String label, value, selected;
  final void Function(String) onTap;
  const _PlatformChip({
    required this.label,
    required this.value,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isSelected = selected == value;
    return GestureDetector(
      onTap: () => onTap(value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? AppTheme.brand.withValues(alpha: 0.15)
              : AppTheme.surfaceLight,
          borderRadius: AppRadius.small,
          border: Border.all(
            color: isSelected ? AppTheme.brand : AppTheme.borderGray,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? AppTheme.brand : AppTheme.textMuted,
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
            fontSize: 13,
          ),
        ),
      ),
    );
  }
}
