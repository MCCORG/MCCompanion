import 'dart:async';
import 'dart:math';
import 'dart:ui' show ImageFilter;
import 'package:material_ui/material_ui.dart';
import '../design/design.dart';
import '../layout/platform.dart';
import '../theme/app_theme.dart';
import '../screens/server_detail_screen.dart';
import '../util/partners_servers.dart';
import '../services/server_status_service.dart';
import '../services/theme_service.dart';
import '../widgets/components/app_toast.dart';
import '../l10n/app_localizations.dart';

class FeaturedServerHero extends StatefulWidget {
  final Future<List<FeaturedServer>>? partnerServersFuture;
  final TextEditingController ipController;
  final TextEditingController portController;
  final bool broadcasting;
  final VoidCallback? onSelected;

  const FeaturedServerHero({
    super.key,
    required this.partnerServersFuture,
    required this.ipController,
    required this.portController,
    this.broadcasting = false,
    this.onSelected,
  });

  @override
  State<FeaturedServerHero> createState() => _FeaturedServerHeroState();
}

class _FeaturedServerHeroState extends State<FeaturedServerHero> {
  List<FeaturedServer> _featuredServers = [];
  late final PageController _heroBgController;
  int _heroBgPage = 0;
  Timer? _heroTimer;
  final Map<String, Future<ServerStatus>> _statusCache = {};

  @override
  void initState() {
    super.initState();
    _heroBgController = PageController();
    ThemeService.instance.addListener(_onThemeChanged);
    widget.partnerServersFuture?.then((list) {
      if (!mounted || list.isEmpty) return;
      final featured = list.where((s) => s.featured).toList();
      setState(() => _featuredServers = featured..shuffle(Random()));
      _startHeroTimer();
    });
  }

  void _onThemeChanged() => setState(() {});

  @override
  void dispose() {
    ThemeService.instance.removeListener(_onThemeChanged);
    _heroBgController.dispose();
    _heroTimer?.cancel();
    super.dispose();
  }

  void _startHeroTimer() {
    _heroTimer?.cancel();
    _heroTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || _featuredServers.isEmpty) return;
      final next = (_heroBgPage + 1) % _featuredServers.length;
      _heroBgController.animateToPage(
        next,
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeInOut,
      );
    });
  }

  void _step(int delta) {
    final count = _featuredServers.length;
    if (count < 2) return;
    _startHeroTimer();
    _heroBgController.animateToPage(
      (_heroBgPage + delta + count) % count,
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
    );
  }

  Widget _arrow(IconData icon, int delta) => Tooltip(
    message: delta < 0
        ? MaterialLocalizations.of(context).previousPageTooltip
        : MaterialLocalizations.of(context).nextPageTooltip,
    child: Material(
      color: DsColor.bg.withValues(alpha: 0.55),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () => _step(delta),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Icon(icon, size: 18, color: DsColor.textSoft),
        ),
      ),
    ),
  );

  Future<ServerStatus> _getHeroStatus(FeaturedServer server) {
    final key = '${server.address}:${server.port}';
    return _statusCache.putIfAbsent(
      key,
      () => ServerStatusService.getStatus(server.address, server.port),
    );
  }

  void _openServer(FeaturedServer server) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ServerDetailScreen.fromSlug(
          slug: server.slug!,
          onPlay: (chosen) {
            Navigator.of(context).pop();
            widget.ipController.text = chosen.host;
            widget.portController.text = chosen.port.toString();
            widget.onSelected?.call();
          },
        ),
      ),
    );
  }

  static const double _height = 164;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final desktop = useClientLayout(context);
    final hero = SizedBox(
      height: _height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (_featuredServers.isEmpty)
            _page(context, null)
          else
            PageView.builder(
              controller: _heroBgController,
              onPageChanged: (i) => setState(() => _heroBgPage = i),
              itemCount: _featuredServers.length,
              itemBuilder: (context, i) => _page(context, _featuredServers[i]),
            ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _heroBadge(
                  icon: Icons.star_rounded,
                  label: l.featuredServerLabel,
                ),
                const Spacer(),
                if (_featuredServers.length > 1) ...[
                  if (desktop) ...[
                    _arrow(Icons.chevron_left_rounded, -1),
                    const SizedBox(width: 6),
                  ],
                  _indicator(),
                  if (desktop) ...[
                    const SizedBox(width: 6),
                    _arrow(Icons.chevron_right_rounded, 1),
                  ],
                ],
              ],
            ),
          ),
        ],
      ),
    );
    if (!desktop) return hero;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: DsRadius.cardR,
          border: Border.all(color: DsColor.line),
        ),
        child: hero,
      ),
    );
  }

  Widget _page(BuildContext context, FeaturedServer? server) {
    final iconUrl = server?.iconUrl;
    final hasIcon = iconUrl != null && iconUrl.isNotEmpty;
    return LayoutBuilder(
      builder: (context, box) {
        final logoSlot = min(120.0, box.maxWidth * 0.32);
        return GestureDetector(
          onTap: server?.slug == null ? null : () => _openServer(server!),
          behavior: HitTestBehavior.opaque,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Container(color: ThemeService.instance.background),
              if (hasIcon)
                Align(
                  alignment: Alignment.centerRight,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 8, top: 18),
                    child: SizedBox(
                      width: logoSlot,
                      height: _height - 30,
                      child: Image.network(
                        iconUrl,
                        cacheHeight:
                            (_height * MediaQuery.devicePixelRatioOf(context))
                                .round(),
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                  ),
                ),
              Padding(
                padding: EdgeInsets.fromLTRB(14, 46, logoSlot + 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            server?.name ?? 'MCCompanion',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              height: 1.15,
                              color: ThemeService.instance.textPrimary,
                            ),
                          ),
                        ),
                        if (server?.slug != null) ...[
                          const SizedBox(width: 8),
                          Icon(
                            Icons.info_outline_rounded,
                            size: 20,
                            color: AppTheme.accent,
                          ),
                        ],
                      ],
                    ),
                    if (server != null && server.description.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        server.description
                            .replaceAll(RegExp(r'\s+'), ' ')
                            .trim(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.35,
                          color: ThemeService.instance.textPrimary.withValues(
                            alpha: 0.65,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        if (server != null)
                          Flexible(
                            child: _HeroStatusBadge(
                              statusFuture: _getHeroStatus(server),
                            ),
                          )
                        else
                          _staticStatusBadge(
                            dot: AppTheme.textMuted,
                            label: '...',
                          ),
                        const SizedBox(width: 8),
                        _playButton(context, server, widget.broadcasting),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _indicator() {
    final count = _featuredServers.length.clamp(0, 6);
    final active = _heroBgPage % _featuredServers.length;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(count, (i) {
        return Container(
          margin: const EdgeInsets.only(left: 4),
          width: 18,
          height: 3,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: i < active ? 0.9 : 0.22),
            borderRadius: BorderRadius.circular(2),
          ),
          child: i == active
              ? TweenAnimationBuilder<double>(
                  key: ValueKey(_heroBgPage),
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(seconds: 5),
                  builder: (_, value, _) => FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: value,
                    child: const ColoredBox(color: Colors.white),
                  ),
                )
              : null,
        );
      }),
    );
  }

  Widget _playButton(
    BuildContext context,
    FeaturedServer? server,
    bool broadcasting,
  ) {
    final disabled = server == null || broadcasting;
    final fg = disabled ? Colors.white.withValues(alpha: 0.4) : Colors.black;
    return GestureDetector(
      onTap: disabled
          ? null
          : () {
              widget.ipController.text = server.address;
              widget.portController.text = server.port.toString();
              AppToast.show(
                context,
                message: server.name,
                icon: Icons.play_arrow_rounded,
                color: AppTheme.accent,
              );
              widget.onSelected?.call();
            },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 28,
        padding: const EdgeInsets.only(left: 9, right: 12),
        decoration: BoxDecoration(
          color: disabled ? Colors.white.withValues(alpha: 0.10) : Colors.white,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.play_arrow_rounded, color: fg, size: 15),
            const SizedBox(width: 3),
            Text(
              AppLocalizations.of(context)!.featuredServerPlay,
              style: TextStyle(
                color: fg,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _heroBadge({required IconData icon, required String label}) {
    return _Glass(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: AppTheme.accent),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
            ),
          ),
        ],
      ),
    );
  }

  Widget _staticStatusBadge({required Color dot, required String label}) {
    return _Glass(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroStatusBadge extends StatelessWidget {
  final Future<ServerStatus> statusFuture;
  const _HeroStatusBadge({required this.statusFuture});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ServerStatus>(
      future: statusFuture,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return _badge(
            dot: Colors.white.withValues(alpha: 0.40),
            label: '...',
            sub: null,
          );
        }
        final status = snapshot.data!;
        if (!status.isOnline) {
          return _badge(
            dot: AppTheme.error.withValues(alpha: 0.80),
            label: AppLocalizations.of(context)!.statusOffline,
            sub: null,
          );
        }
        final playerText = (status.players != null && status.maxPlayers != null)
            ? '${status.players} / ${status.maxPlayers}'
            : null;
        return _badge(
          dot: const Color(0xFF4ADE80),
          label: AppLocalizations.of(context)!.statusOnline,
          sub: playerText,
        );
      },
    );
  }

  Widget _badge({
    required Color dot,
    required String label,
    required String? sub,
  }) {
    final live = sub != null;
    return _Glass(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          live
              ? _PulseDot(color: dot)
              : Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
                ),
          const SizedBox(width: 6),
          Text(
            live ? sub : label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          if (live) ...[
            const SizedBox(width: 4),
            Text(
              label.toLowerCase(),
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.65),
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Glass extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  const _Glass({required this.child, required this.padding});

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(99);
    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.10),
            borderRadius: radius,
            border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
          ),
          child: child,
        ),
      ),
    );
  }
}

class _PulseDot extends StatefulWidget {
  final Color color;
  const _PulseDot({required this.color});

  @override
  State<_PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<_PulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 6,
      height: 6,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (_, _) {
          final t = _controller.value;
          return Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 6 + 8 * t,
                height: 6 + 8 * t,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.color.withValues(alpha: 0.45 * (1 - t)),
                ),
              ),
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.color,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
