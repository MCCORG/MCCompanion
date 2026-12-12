import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import '../../l10n/app_localizations.dart';
import '../../models/user_model.dart';
import '../../network/nethernet/nethernet_phase.dart';
import '../../theme/app_theme.dart';
import '../../util/user_servers.dart';
import '../../util/connector_prefs.dart';
import '../../util/partners_servers.dart';
import '../../services/navigation_controller.dart';
import '../../util/howto_prefs.dart';
import '../../widgets/dialogs/howto_dialogs.dart';
import '../../widgets/featured_server_hero.dart';
import '../../design/design.dart';
import 'link_panel.dart';

enum PanelMode { lan, friends }

class _ModeConfig {
  final PanelMode mode;
  final FaIconData icon;
  final Color color;
  const _ModeConfig({
    required this.mode,
    required this.icon,
    required this.color,
  });
}

class ConnectionPanel extends StatefulWidget {
  const ConnectionPanel({
    super.key,
    required this.ipController,
    required this.portController,
    required this.broadcastingNotifier,
    this.phaseNotifier,
    required this.onStartBroadcast,
    required this.onStopBroadcast,
    required this.savedServers,
    required this.onServerSelected,
    required this.onManageServers,
    required this.onResourcePack,
    required this.selectedRelayIp,
    required this.onRelayChanged,
    required this.friendsMode,
    required this.onFriendsModeChanged,
    required this.navigationController,
    required this.partnerServersFuture,
    required this.onOpenPartnerServers,
    this.bedrockAccounts = const [],
    this.selectedBedrockXuid,
    this.onBedrockAccountChanged,
    this.navChipsBuilder,
    this.resourcePackConfigured = false,
    this.resourcePackEnabled = false,
    this.resourcePackName,
    this.onResourcePackToggle,
    this.resourcePackLoading = false,
    this.onDeleteServer,
    this.availableHeight,
  });

  final TextEditingController ipController;
  final TextEditingController portController;
  final ValueNotifier<bool> broadcastingNotifier;
  final ValueNotifier<NetherNetPhase>? phaseNotifier;
  final Future<void> Function(PanelMode) onStartBroadcast;
  final VoidCallback onStopBroadcast;
  final List<UserServer> savedServers;
  final Function(UserServer) onServerSelected;
  final VoidCallback onManageServers;
  final VoidCallback onResourcePack;
  final String? selectedRelayIp;
  final void Function(String?) onRelayChanged;
  final bool friendsMode;
  final ValueChanged<bool> onFriendsModeChanged;
  final NavigationController navigationController;
  final Future<List<FeaturedServer>>? partnerServersFuture;
  final VoidCallback onOpenPartnerServers;
  final List<BedrockAccount> bedrockAccounts;
  final String? selectedBedrockXuid;
  final ValueChanged<String>? onBedrockAccountChanged;
  final Widget Function(bool consoleVisible)? navChipsBuilder;

  final bool resourcePackConfigured;
  final bool resourcePackEnabled;
  final String? resourcePackName;
  final ValueChanged<bool>? onResourcePackToggle;
  final bool resourcePackLoading;
  final Function(int index)? onDeleteServer;

  final double? availableHeight;

  @override
  State<ConnectionPanel> createState() => _ConnectionPanelState();
}

class _ConnectionPanelState extends State<ConnectionPanel> {
  PanelMode _mode = PanelMode.lan;

  bool _broadcasting = false;
  bool _starting = false;

  static const _modes = [
    _ModeConfig(
      mode: PanelMode.lan,
      icon: FontAwesomeIcons.xbox,
      color: AppTheme.modeXbox,
    ),
    _ModeConfig(
      mode: PanelMode.friends,
      icon: FontAwesomeIcons.userGroup,
      color: AppTheme.modeFriends,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _mode = widget.friendsMode ? PanelMode.friends : PanelMode.lan;
    unawaited(_restoreMode());
    _broadcasting = widget.broadcastingNotifier.value;

    widget.broadcastingNotifier.addListener(_onBroadcastingChanged);
    widget.ipController.addListener(_onControllerChanged);
    widget.portController.addListener(_onControllerChanged);
  }

  Future<void> _restoreMode() async {
    final saved = await ConnectorPrefs.loadMode();
    if (!mounted || saved == null) return;
    final mode = PanelMode.values.firstWhere(
      (m) => m.name == saved,
      orElse: () => _mode,
    );
    if (mode == _mode) return;
    setState(() => _mode = mode);
    widget.onFriendsModeChanged(mode == PanelMode.friends);
  }

  void _applyMode(PanelMode mode) {
    setState(() => _mode = mode);
    unawaited(ConnectorPrefs.saveMode(mode.name));
    widget.onFriendsModeChanged(mode == PanelMode.friends);
  }

  void _onBroadcastingChanged() {
    if (mounted) {
      setState(() => _broadcasting = widget.broadcastingNotifier.value);
    }
  }

  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.broadcastingNotifier.removeListener(_onBroadcastingChanged);
    widget.ipController.removeListener(_onControllerChanged);
    widget.portController.removeListener(_onControllerChanged);
    super.dispose();
  }

  Future<void> _handleStart() async {
    if (_starting || widget.resourcePackLoading) return;
    setState(() => _starting = true);

    try {
      await widget.onStartBroadcast(_mode);
    } finally {
      if (mounted) setState(() => _starting = false);
    }

    if (!mounted || !_broadcasting) return;

    if (!await HowToPrefs.isAutoShowEnabled(HowToTopic.xbox)) return;
    if (!mounted) return;

    switch (_mode) {
      case PanelMode.lan:
        await HowToDialogs.showXboxInstructions(context);
      case PanelMode.friends:
        break;
    }
  }

  String _modeLabel(PanelMode mode, AppLocalizations loc) => switch (mode) {
    PanelMode.lan => loc.labelXbox,
    PanelMode.friends => loc.labelFriendBot,
  };

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final broadcasting = _broadcasting;

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 900;
        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: wide ? double.infinity : 720),
            child: wide
                ? _buildWideLayout(broadcasting, loc)
                : _buildNarrowLayout(broadcasting, loc),
          ),
        );
      },
    );
  }

  Widget _hero(bool broadcasting) => FeaturedServerHero(
    partnerServersFuture: widget.partnerServersFuture,
    ipController: widget.ipController,
    portController: widget.portController,
    broadcasting: broadcasting,
  );

  Widget _buildNarrowLayout(bool broadcasting, AppLocalizations loc) {
    final column = _narrowColumn(broadcasting, loc);
    final minHeight = widget.availableHeight;
    if (minHeight == null || minHeight <= 0) return column;
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: column,
    );
  }

  Widget _narrowColumn(bool broadcasting, AppLocalizations loc) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        _hero(broadcasting),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            DsSpace.gutter,
            DsSpace.xl,
            DsSpace.gutter,
            DsSpace.xxl,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildLinkPanel(broadcasting, loc),
              if (_mode == PanelMode.lan &&
                  widget.bedrockAccounts.length > 1) ...[
                const SizedBox(height: DsSpace.md),
                Align(
                  alignment: Alignment.centerLeft,
                  child: _BedrockAccountSelector(
                    accounts: widget.bedrockAccounts,
                    selectedXuid: widget.selectedBedrockXuid,
                    onChanged: widget.onBedrockAccountChanged,
                    color: _modes.firstWhere((c) => c.mode == _mode).color,
                    enabled: !broadcasting,
                  ),
                ),
              ],
              const SizedBox(height: DsSpace.lg),
              _buildStatus(broadcasting, loc),
              _buildStartButton(broadcasting, loc),
              const SizedBox(height: DsSpace.md),
              Align(
                alignment: Alignment.center,
                child: DsButton(
                  label: loc.console,
                  icon: Icons.terminal_rounded,
                  tone: DsButtonTone.quiet,
                  size: DsButtonSize.small,
                  onPressed: () =>
                      widget.navigationController.showConsole(context),
                ),
              ),
              if (widget.navChipsBuilder != null) ...[
                const SizedBox(height: DsSpace.section),
                widget.navChipsBuilder!(false),
              ],
            ],
          ),
        ),
        const SizedBox.shrink(),
      ],
    );
  }

  String _modeDescription(PanelMode mode, AppLocalizations loc) =>
      switch (mode) {
        PanelMode.lan => loc.howToXboxSubtitle,
        PanelMode.friends => loc.howToFriendsSubtitle,
      };

  IconData _modeIcon(PanelMode mode) => switch (mode) {
    PanelMode.lan => Icons.sports_esports_rounded,
    PanelMode.friends => Icons.group_rounded,
  };

  Widget _buildLinkPanel(bool broadcasting, AppLocalizations loc) {
    return LinkPanel<PanelMode>(
      consoleTitle: loc.modeLabel,
      serverTitle: loc.serversSection,
      manageLabel: loc.manageServers,
      changeLabel: loc.changeLabel,
      chooseLabel: loc.chooseServerTitle,
      modes: [
        for (final cfg in _modes)
          LinkOption(
            value: cfg.mode,
            label: _modeLabel(cfg.mode, loc),
            icon: _modeIcon(cfg.mode),
            description: _modeDescription(cfg.mode, loc),
          ),
      ],
      mode: _mode,
      onModeChanged: broadcasting ? null : _applyMode,
      servers: widget.savedServers,
      selectedAddress: widget.ipController.text.trim(),
      selectedPort: int.tryParse(widget.portController.text),
      onServerSelected: widget.onServerSelected,
      onManageServers: widget.onManageServers,
      broadcasting: broadcasting,
      packTitle: loc.rpScreenTitle,
      packLabel: widget.resourcePackConfigured
          ? (widget.resourcePackName ?? loc.rpScreenTitle)
          : loc.none,
      packStatus: widget.resourcePackConfigured
          ? (widget.resourcePackEnabled ? loc.active : loc.rpDisabled)
          : null,
      packEnabled: widget.resourcePackConfigured && widget.resourcePackEnabled,
      packConfigured: widget.resourcePackConfigured,
      packLoading: widget.resourcePackLoading,
      onPackChange: widget.onResourcePack,
    );
  }

  Widget _buildWideLayout(bool broadcasting, AppLocalizations loc) {
    final body = Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          width: 300,
          decoration: BoxDecoration(
            border: Border(right: BorderSide(color: DsColor.line)),
          ),
          child: _buildWideServerList(broadcasting, loc),
        ),
        Expanded(child: _buildWideDetail(broadcasting, loc)),
      ],
    );
    final height = widget.availableHeight;
    return height == null ? body : SizedBox(height: height, child: body);
  }

  Widget _buildWideDetail(bool broadcasting, AppLocalizations loc) {
    final selected = _selectedServer;
    final address = widget.ipController.text.trim();
    final hasTarget = address.isNotEmpty;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        DsSpace.xxl,
        DsSpace.xl,
        DsSpace.xxl,
        DsSpace.xxl,
      ),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DsCard(
                padding: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(DsSpace.xl),
                      child: Row(
                        children: [
                          Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              color: DsColor.accent.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: DsColor.accent.withValues(alpha: 0.3),
                              ),
                            ),
                            child: Icon(
                              Icons.dns_rounded,
                              color: DsColor.accent,
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: DsSpace.lg),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  selected?.name ??
                                      (hasTarget
                                          ? address
                                          : loc.chooseServerTitle),
                                  style: DsType.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if (hasTarget) ...[
                                  const SizedBox(height: DsSpace.xxs),
                                  SelectableText(
                                    '$address:${widget.portController.text}',
                                    style: DsType.mono.copyWith(
                                      fontSize: 12.5,
                                      color: DsColor.textSoft,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: DsSpace.xl,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _detailSection(
                            loc.modeLabel,
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    for (final cfg in _modes) ...[
                                      if (cfg != _modes.first)
                                        const SizedBox(width: DsSpace.sm),
                                      Expanded(
                                        child: _modeChip(
                                          cfg,
                                          broadcasting,
                                          loc,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                if (_mode == PanelMode.lan &&
                                    widget.bedrockAccounts.length > 1) ...[
                                  const SizedBox(height: DsSpace.md),
                                  _BedrockAccountSelector(
                                    accounts: widget.bedrockAccounts,
                                    selectedXuid: widget.selectedBedrockXuid,
                                    onChanged: widget.onBedrockAccountChanged,
                                    color: _modes
                                        .firstWhere((c) => c.mode == _mode)
                                        .color,
                                    enabled: !broadcasting,
                                  ),
                                ],
                              ],
                            ),
                          ),
                          _detailSection(
                            loc.rpScreenTitle,
                            _packRow(loc, broadcasting, caption: false),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.all(DsSpace.xl),
                      decoration: BoxDecoration(
                        color: DsColor.inset.withValues(alpha: 0.5),
                        border: Border(top: BorderSide(color: DsColor.line)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildStatus(broadcasting, loc),
                          _buildStartButton(broadcasting, loc),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: DsSpace.xxl),
              _hero(broadcasting),
            ],
          ),
        ),
      ),
    );
  }

  Widget _detailSection(String label, Widget child) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: DsSpace.lg),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: DsColor.line)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Padding(
              padding: const EdgeInsets.only(top: DsSpace.md),
              child: Text(label, style: DsType.label),
            ),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }

  UserServer? get _selectedServer {
    final address = widget.ipController.text.trim();
    final port = int.tryParse(widget.portController.text);
    if (address.isEmpty) return null;
    for (final server in widget.savedServers) {
      if (server.address == address && server.port == port) return server;
    }
    return null;
  }

  Widget _modeChip(_ModeConfig cfg, bool broadcasting, AppLocalizations loc) {
    final active = cfg.mode == _mode;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: broadcasting ? null : () => _applyMode(cfg.mode),
        borderRadius: DsRadius.controlR,
        child: AnimatedContainer(
          duration: DsDuration.fast,
          padding: const EdgeInsets.symmetric(
            horizontal: DsSpace.md,
            vertical: DsSpace.md,
          ),
          decoration: BoxDecoration(
            color: active
                ? DsColor.accent.withValues(alpha: 0.12)
                : DsColor.inset,
            borderRadius: DsRadius.controlR,
            border: Border.all(color: active ? DsColor.accent : DsColor.line),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                _modeIcon(cfg.mode),
                size: 17,
                color: active ? DsColor.accent : DsColor.textFaint,
              ),
              const SizedBox(width: DsSpace.sm),
              Flexible(
                child: Text(
                  _modeLabel(cfg.mode, loc),
                  style: DsType.body.copyWith(
                    color: active ? DsColor.text : DsColor.textSoft,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _packRow(
    AppLocalizations loc,
    bool broadcasting, {
    bool caption = true,
  }) {
    final configured = widget.resourcePackConfigured;
    final on = configured && widget.resourcePackEnabled;

    return Row(
      children: [
        Icon(
          Icons.extension_rounded,
          size: 18,
          color: on ? DsColor.accent : DsColor.textFaint,
        ),
        const SizedBox(width: DsSpace.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (caption) ...[
                Text(loc.rpScreenTitle, style: DsType.caption),
                const SizedBox(height: DsSpace.xxs),
              ],
              Text(
                configured
                    ? (widget.resourcePackName ?? loc.rpScreenTitle)
                    : loc.none,
                style: DsType.bodyStrong,
              ),
            ],
          ),
        ),
        if (configured)
          DsSwitch(
            value: on,
            onChanged: broadcasting || widget.onResourcePackToggle == null
                ? null
                : (value) => widget.onResourcePackToggle!(value),
          ),
        const SizedBox(width: DsSpace.sm),
        DsButton(
          label: loc.changeLabel,
          tone: DsButtonTone.neutral,
          size: DsButtonSize.small,
          onPressed: broadcasting ? null : widget.onResourcePack,
        ),
      ],
    );
  }

  Widget _buildWideServerList(bool broadcasting, AppLocalizations loc) {
    final selectedAddress = widget.ipController.text.trim();
    final selectedPort = int.tryParse(widget.portController.text);
    final servers = widget.savedServers;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          constraints: const BoxConstraints(minHeight: 64),
          margin: const EdgeInsets.only(bottom: DsSpace.sm),
          padding: const EdgeInsets.fromLTRB(
            DsSpace.lg,
            DsSpace.sm,
            DsSpace.md,
            DsSpace.sm,
          ),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: DsColor.line)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  loc.serversSection,
                  style: DsType.title.copyWith(fontSize: 18),
                ),
              ),
              DsIconButton(
                icon: Icons.add_rounded,
                tooltip: loc.addServer,
                size: 32,
                onPressed: broadcasting ? null : widget.onManageServers,
              ),
            ],
          ),
        ),
        Expanded(
          child: servers.isEmpty
              ? DsEmptyState(
                  icon: Icons.dns_rounded,
                  title: loc.chooseServerTitle,
                  action: DsButton(
                    label: loc.addServer,
                    icon: Icons.add_rounded,
                    tone: DsButtonTone.neutral,
                    size: DsButtonSize.small,
                    onPressed: broadcasting ? null : widget.onManageServers,
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.symmetric(horizontal: DsSpace.sm),
                  children: [
                    for (final server in servers)
                      _ServerRow(
                        server: server,
                        selected:
                            server.address == selectedAddress &&
                            server.port == selectedPort,
                        onTap: broadcasting
                            ? null
                            : () => widget.onServerSelected(server),
                      ),
                  ],
                ),
        ),
        Container(
          padding: const EdgeInsets.all(DsSpace.sm),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: DsColor.line)),
          ),
          child: DsButton(
            label: loc.manageServers,
            icon: Icons.tune_rounded,
            tone: DsButtonTone.quiet,
            size: DsButtonSize.small,
            expand: true,
            onPressed: broadcasting ? null : widget.onManageServers,
          ),
        ),
      ],
    );
  }

  Widget _buildStatus(bool broadcasting, AppLocalizations loc) {
    final notifier = widget.phaseNotifier;
    if (!broadcasting || notifier == null) return const SizedBox.shrink();

    return ValueListenableBuilder<NetherNetPhase>(
      valueListenable: notifier,
      builder: (context, phase, _) {
        final (String title, String? hint) = switch (phase) {
          NetherNetPhase.waiting => (loc.waitingForConsole, loc.consoleLanHint),
          NetherNetPhase.consoleFound => (loc.consoleFound, null),
          NetherNetPhase.connecting => (loc.consoleConnecting, null),
          NetherNetPhase.connected => (
            loc.consoleHandedOver,
            loc.consoleHandedOverHint,
          ),
          NetherNetPhase.failed => (
            loc.consoleConnectFailed,
            loc.consoleConnectFailedHint,
          ),
        };
        final borderColor = switch (phase) {
          NetherNetPhase.consoleFound ||
          NetherNetPhase.connected => DsColor.success.withValues(alpha: 0.5),
          NetherNetPhase.failed => DsColor.danger.withValues(alpha: 0.5),
          _ => DsColor.line,
        };
        final Widget indicator = switch (phase) {
          NetherNetPhase.consoleFound || NetherNetPhase.connected => Icon(
            Icons.check_circle_rounded,
            size: 18,
            color: DsColor.success,
          ),
          NetherNetPhase.failed => Icon(
            Icons.error_rounded,
            size: 18,
            color: DsColor.danger,
          ),
          _ => SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: DsColor.accent,
            ),
          ),
        };

        return Padding(
          padding: const EdgeInsets.only(bottom: DsSpace.md),
          child: AnimatedContainer(
            duration: DsDuration.normal,
            padding: const EdgeInsets.all(DsSpace.md),
            decoration: BoxDecoration(
              color: DsColor.inset,
              borderRadius: DsRadius.controlR,
              border: Border.all(color: borderColor),
            ),
            child: AnimatedSwitcher(
              duration: DsDuration.normal,
              child: Row(
                key: ValueKey(phase),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: indicator,
                  ),
                  const SizedBox(width: DsSpace.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(title, style: DsType.bodyStrong),
                        if (hint != null) ...[
                          const SizedBox(height: DsSpace.xxs),
                          Text(hint, style: DsType.caption),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildStartButton(bool broadcasting, AppLocalizations loc) {
    final hasServer = widget.ipController.text.trim().isNotEmpty;
    final busy = _starting || widget.resourcePackLoading;
    final enabled = !busy && (broadcasting || hasServer);

    final label = broadcasting
        ? loc.stopBroadcasting
        : switch (_mode) {
            PanelMode.lan => loc.startBroadcasting,
            PanelMode.friends => loc.startFriendsMode,
          };

    return DsButton(
      label: label,
      icon: broadcasting ? Icons.stop_rounded : Icons.play_arrow_rounded,
      tone: broadcasting ? DsButtonTone.danger : DsButtonTone.accent,
      size: DsButtonSize.large,
      busy: busy,
      expand: true,
      onPressed: enabled
          ? (broadcasting ? widget.onStopBroadcast : _handleStart)
          : null,
    );
  }
}

class _BedrockAccountSelector extends StatelessWidget {
  final List<BedrockAccount> accounts;
  final String? selectedXuid;
  final ValueChanged<String>? onChanged;
  final Color color;
  final bool enabled;

  const _BedrockAccountSelector({
    required this.accounts,
    required this.selectedXuid,
    required this.onChanged,
    required this.color,
    required this.enabled,
  });

  BedrockAccount get _selected => accounts.firstWhere(
    (a) => a.xboxXuid == selectedXuid,
    orElse: () => accounts.first,
  );

  @override
  Widget build(BuildContext context) {
    final account = _selected;
    final label = account.xboxGamertag ?? account.xboxXuid;

    return GestureDetector(
      onTap: enabled ? () => _showPicker(context) : null,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.sports_esports_rounded,
            size: 10,
            color: enabled
                ? color.withValues(alpha: 0.70)
                : AppTheme.textDisabled,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: enabled ? AppTheme.textSecondary : AppTheme.textDisabled,
            ),
          ),
          const SizedBox(width: 3),
          Icon(
            Icons.arrow_drop_down_rounded,
            size: 13,
            color: enabled ? AppTheme.textMuted : AppTheme.textDisabled,
          ),
        ],
      ),
    );
  }

  void _showPicker(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.surfaceRaisedSolid,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                AppLocalizations.of(context)!.selectBedrockAccount,
                style: TextStyle(
                  color: AppTheme.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              ...accounts.map((a) {
                final isSelected =
                    a.xboxXuid == selectedXuid ||
                    (selectedXuid == null && a == accounts.first);
                final name = a.xboxGamertag ?? a.xboxXuid;
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.sports_esports_rounded,
                    color: isSelected ? AppTheme.accent : AppTheme.textMuted,
                    size: 20,
                  ),
                  title: Text(
                    name,
                    style: TextStyle(
                      color: isSelected
                          ? AppTheme.textPrimary
                          : AppTheme.textSecondary,
                      fontWeight: isSelected
                          ? FontWeight.w600
                          : FontWeight.w400,
                    ),
                  ),
                  trailing: isSelected
                      ? Icon(
                          Icons.check_rounded,
                          color: AppTheme.accent,
                          size: 18,
                        )
                      : null,
                  onTap: () {
                    onChanged?.call(a.xboxXuid);
                    Navigator.pop(sheetContext);
                  },
                );
              }),
            ],
          ),
        ),
      ),
    );
  }
}

class _Hoverable extends StatefulWidget {
  final VoidCallback? onTap;
  final Widget Function(bool hovered) builder;

  const _Hoverable({required this.onTap, required this.builder});

  @override
  State<_Hoverable> createState() => _HoverableState();
}

class _HoverableState extends State<_Hoverable> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: enabled ? (_) => setState(() => _hovered = true) : null,
      onExit: enabled ? (_) => setState(() => _hovered = false) : null,
      child: GestureDetector(
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: widget.builder(enabled && _hovered),
      ),
    );
  }
}

class _ServerRow extends StatefulWidget {
  final UserServer server;
  final bool selected;
  final VoidCallback? onTap;

  const _ServerRow({
    required this.server,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_ServerRow> createState() => _ServerRowState();
}

class _ServerRowState extends State<_ServerRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    return MouseRegion(
      cursor: widget.onTap == null
          ? SystemMouseCursors.basic
          : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: DsDuration.fast,
          margin: const EdgeInsets.symmetric(vertical: 1),
          padding: const EdgeInsets.symmetric(
            horizontal: DsSpace.md,
            vertical: DsSpace.sm + 1,
          ),
          decoration: BoxDecoration(
            color: selected
                ? DsColor.accent.withValues(alpha: 0.13)
                : _hover
                ? DsColor.text.withValues(alpha: 0.05)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Row(
            children: [
              Icon(
                Icons.dns_rounded,
                size: 17,
                color: selected ? DsColor.accent : DsColor.textFaint,
              ),
              const SizedBox(width: DsSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.server.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: DsType.label.copyWith(
                        color: DsColor.text,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
                    Text(
                      '${widget.server.address}:${widget.server.port}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: DsType.caption.copyWith(fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              if (selected)
                Icon(Icons.check_rounded, size: 16, color: DsColor.accent),
            ],
          ),
        ),
      ),
    );
  }
}
