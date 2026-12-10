import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../services/server_directory_service.dart';
import '../theme/app_theme.dart';
import '../design/design.dart';
import '../util/directory_server.dart';
import '../widgets/components/app_toast.dart';
import '../widgets/components/swipe_back.dart';
import '../widgets/server_list_card.dart';
import 'server_detail_screen.dart';
import '../layout/bar_inset.dart';

class ServerListScreen extends StatefulWidget {
  const ServerListScreen({
    super.key,
    required this.ipController,
    required this.portController,
    required this.onBack,
    this.onPlay,
  });

  final TextEditingController ipController;
  final TextEditingController portController;
  final VoidCallback onBack;
  final VoidCallback? onPlay;

  @override
  State<ServerListScreen> createState() => _ServerListScreenState();
}

class _ServerListScreenState extends State<ServerListScreen> {
  List<(String, String)> _sorts(AppLocalizations l) => [
    ('votes', l.serverListSortVotes),
    ('players', l.serverListSortPlayers),
    ('peak', l.serverListSortPeak),
    ('newest', l.serverListSortNewest),
    ('name', l.serverListSortName),
  ];

  List<(String, String)> _editions(AppLocalizations l) => [
    ('', l.serverListEditionAny),
    ('java', l.serverListEditionJava),
    ('MCPE', l.serverListEditionBedrock),
  ];

  static const List<(int?, int?)> _playerRanges = [
    (null, null),
    (null, 10),
    (10, 50),
    (50, 250),
    (250, 1000),
    (1000, null),
  ];

  String _playerRangeLabel(AppLocalizations l, (int?, int?) range) =>
      switch (range) {
        (null, null) => l.serverListPlayersAny,
        (null, final max?) => '< $max',
        (final min?, null) => '$min+',
        (final min?, final max?) => '$min-$max',
      };

  final _searchController = TextEditingController();
  final _scrollController = ScrollController();

  final List<DirectoryServer> _servers = [];
  List<ServerTag> _tags = const [];

  String _query = '';
  String? _tag;
  String _edition = '';
  String _sort = 'votes';
  (int?, int?) _players = (null, null);

  int _page = 0;
  int _total = 0;
  bool _loading = true;
  bool _loadingMore = false;
  bool _failed = false;

  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _load();
    ServerDirectoryService.fetchTags().then((tags) {
      if (mounted) setState(() => _tags = tags);
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted || value.trim() == _query) return;
      setState(() => _query = value.trim());
      _load();
    });
  }

  void _onScroll() {
    if (_loading || _loadingMore) return;
    if (_servers.length >= _total) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 600) _loadMore();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
      _page = 0;
    });

    final page = await ServerDirectoryService.fetchServers(
      search: _query,
      tag: _tag,
      edition: _edition,
      sort: _sort,
      minPlayers: _players.$1,
      maxPlayers: _players.$2,
    );

    if (!mounted) return;
    setState(() {
      _servers
        ..clear()
        ..addAll(_rotateSponsored(page.servers));
      _total = page.total;
      _loading = false;
      _failed =
          page.servers.isEmpty &&
          _query.isEmpty &&
          _tag == null &&
          _players == (null, null);
    });
  }

  int get _sponsoredCount {
    var count = 0;
    for (final server in _servers) {
      if (!server.featured) break;
      count++;
    }
    return count;
  }

  List<DirectoryServer> _rotateSponsored(List<DirectoryServer> servers) {
    final premium = servers.where((s) => s.premium).toList()..shuffle();
    final standard = servers.where((s) => s.featured && !s.premium).toList()
      ..shuffle();
    return [...premium, ...standard, ...servers.where((s) => !s.featured)];
  }

  Future<void> _loadMore() async {
    setState(() => _loadingMore = true);

    final next = _page + 1;
    final page = await ServerDirectoryService.fetchServers(
      search: _query,
      tag: _tag,
      edition: _edition,
      sort: _sort,
      minPlayers: _players.$1,
      maxPlayers: _players.$2,
      page: next,
    );

    if (!mounted) return;
    setState(() {
      _page = next;
      _servers.addAll(page.servers);
      if (page.total > 0) _total = page.total;
      _loadingMore = false;
    });
  }

  Future<void> _openDetails(DirectoryServer server) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ServerDetailScreen(
          server: server,
          onPlay: (chosen) {
            Navigator.of(context).pop();
            _play(chosen);
          },
        ),
      ),
    );
  }

  void _play(DirectoryServer server) {
    widget.ipController.text = server.host;
    widget.portController.text = server.port.toString();

    AppToast.show(
      context,
      message: AppLocalizations.of(
        context,
      )!.selectedFeaturedServer(server.name),
      icon: Icons.play_arrow_rounded,
      color: AppTheme.success,
      duration: const Duration(seconds: 2),
    );

    (widget.onPlay ?? widget.onBack)();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return SwipeBack(
      onBack: widget.onBack,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: RefreshIndicator(
            onRefresh: _load,
            color: AppTheme.accent,
            backgroundColor: AppTheme.surfaceRaised,
            child: CustomScrollView(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    DsSpace.gutter,
                    DsSpace.md,
                    DsSpace.gutter,
                    DsSpace.xs,
                  ),
                  sliver: SliverToBoxAdapter(child: _filters()),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    DsSpace.gutter,
                    DsSpace.xs,
                    DsSpace.gutter,
                    DsSpace.xs,
                  ),
                  sliver: SliverToBoxAdapter(child: _playerChips()),
                ),
                if (_tags.isNotEmpty)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                      DsSpace.gutter,
                      DsSpace.xs,
                      DsSpace.gutter,
                      DsSpace.sm,
                    ),
                    sliver: SliverToBoxAdapter(child: _tagChips()),
                  ),
                if (_loading)
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(child: _Spinner()),
                  )
                else if (_servers.isEmpty)
                  SliverFillRemaining(hasScrollBody: false, child: _empty())
                else
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      DsSpace.gutter,
                      DsSpace.xs,
                      DsSpace.gutter,
                      DsSpace.xxxl + BarInset.of(context),
                    ),
                    sliver: SliverList.separated(
                      itemCount: _servers.length + (_loadingMore ? 1 : 0),
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: DsSpace.sm),
                      itemBuilder: (context, i) {
                        if (i >= _servers.length) {
                          return const Padding(
                            padding: EdgeInsets.symmetric(vertical: 20),
                            child: Center(child: _Spinner()),
                          );
                        }
                        final server = _servers[i];
                        final card = ServerListCard(
                          server: server,
                          rank: server.featured
                              ? null
                              : i + 1 - _sponsoredCount,
                          onPlay: () => _play(server),
                          onOpenDetails: () => _openDetails(server),
                        );
                        final firstSponsored = i == 0 && server.featured;
                        final firstRanked =
                            !server.featured &&
                            _sponsoredCount > 0 &&
                            i == _sponsoredCount;
                        if (!firstSponsored && !firstRanked) return card;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: EdgeInsets.only(
                                top: firstRanked ? DsSpace.md : 0,
                                bottom: DsSpace.sm,
                                left: DsSpace.xxs,
                              ),
                              child: Text(
                                firstSponsored
                                    ? l.serverListSponsored
                                    : l.serverListTop,
                                style: DsType.caption.copyWith(
                                  color: firstSponsored
                                      ? DsColor.gold
                                      : DsColor.textSoft,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.8,
                                ),
                              ),
                            ),
                            card,
                          ],
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _filters() {
    final l = AppLocalizations.of(context)!;
    return DsField(
      controller: _searchController,
      onChanged: _onSearchChanged,
      hint: l.serverListSearchHint,
      icon: Icons.search_rounded,
    );
  }

  Widget _menuChip({
    required IconData icon,
    required String value,
    required List<(String, String)> items,
    required ValueChanged<String> onChanged,
  }) {
    final label = items
        .firstWhere((item) => item.$1 == value, orElse: () => items.first)
        .$2;
    return PopupMenuButton<String>(
      initialValue: value,
      tooltip: '',
      color: DsColor.surface,
      position: PopupMenuPosition.under,
      shape: RoundedRectangleBorder(
        borderRadius: DsRadius.controlR,
        side: BorderSide(color: DsColor.line),
      ),
      onSelected: onChanged,
      itemBuilder: (_) => [
        for (final item in items)
          PopupMenuItem(
            value: item.$1,
            child: Text(
              item.$2,
              style: DsType.label.copyWith(
                color: item.$1 == value ? DsColor.accent : DsColor.text,
              ),
            ),
          ),
      ],
      child: Container(
        height: 30,
        padding: const EdgeInsets.only(left: DsSpace.md, right: DsSpace.sm),
        decoration: BoxDecoration(
          color: DsColor.surface,
          borderRadius: DsRadius.pillR,
          border: Border.all(color: DsColor.lineStrong),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: DsColor.textSoft),
            const SizedBox(width: DsSpace.xs + 2),
            Text(
              label,
              style: DsType.caption.copyWith(
                color: DsColor.text,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: DsSpace.xxs),
            Icon(Icons.expand_more, size: 16, color: DsColor.textFaint),
          ],
        ),
      ),
    );
  }

  Widget _playerChips() {
    final l = AppLocalizations.of(context)!;
    return SizedBox(
      height: 30,
      child: DsHScroll(
        child: Row(
          children: [
            _menuChip(
              icon: Icons.sort_rounded,
              value: _sort,
              items: _sorts(l),
              onChanged: (value) {
                if (value == _sort) return;
                setState(() => _sort = value);
                _load();
              },
            ),
            const SizedBox(width: 6),
            _menuChip(
              icon: Icons.sports_esports_outlined,
              value: _edition,
              items: _editions(l),
              onChanged: (value) {
                if (value == _edition) return;
                setState(() => _edition = value);
                _load();
              },
            ),
            const SizedBox(width: DsSpace.md),
            Tooltip(
              message: l.serverListPlayersHint,
              child: Icon(
                Icons.people_alt_outlined,
                size: 16,
                color: DsColor.textFaint,
              ),
            ),
            for (final range in _playerRanges) ...[
              const SizedBox(width: 6),
              _chip(
                label: _playerRangeLabel(l, range),
                count: null,
                active: _players == range,
                onTap: () {
                  if (_players == range) return;
                  setState(() => _players = range);
                  _load();
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _tagChips() {
    return SizedBox(
      height: 30,
      child: DsHScroll(
        child: Row(
          children: [
            for (var i = 0; i < _tags.length + 1; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              _tagChipAt(i),
            ],
          ],
        ),
      ),
    );
  }

  Widget _tagChipAt(int i) {
    {
      {
        if (i == 0) {
          return _chip(
            label: AppLocalizations.of(context)!.serverListAllCategories,
            count: null,
            active: _tag == null,
            onTap: () {
              setState(() => _tag = null);
              _load();
            },
          );
        }
        final tag = _tags[i - 1];
        return _chip(
          label: tag.tag,
          count: tag.count,
          active: _tag == tag.tag,
          onTap: () {
            setState(() => _tag = _tag == tag.tag ? null : tag.tag);
            _load();
          },
        );
      }
    }
  }

  Widget _chip({
    required String label,
    required int? count,
    required bool active,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: DsRadius.pillR,
        child: AnimatedContainer(
          duration: DsDuration.fast,
          padding: const EdgeInsets.symmetric(horizontal: DsSpace.md),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active
                ? DsColor.accent.withValues(alpha: 0.12)
                : DsColor.surface,
            borderRadius: DsRadius.pillR,
            border: Border.all(
              color: active
                  ? DsColor.accent.withValues(alpha: 0.35)
                  : DsColor.line,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: DsType.caption.copyWith(
                  color: active ? DsColor.accent : DsColor.textSoft,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (count != null) ...[
                const SizedBox(width: DsSpace.xs + 1),
                Text('$count', style: DsType.caption.copyWith(fontSize: 11.5)),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _empty() {
    final l = AppLocalizations.of(context)!;
    return Center(
      child: DsEmptyState(
        icon: _failed ? Icons.cloud_off_rounded : Icons.search_off_rounded,
        title: _failed ? l.serverListLoadFailed : l.serverListNoMatch,
        message: _failed ? l.serverListLoadFailedHint : l.serverListNoMatchHint,
        action: _failed
            ? DsButton(
                label: l.rpRetry,
                icon: Icons.refresh_rounded,
                tone: DsButtonTone.neutral,
                size: DsButtonSize.small,
                onPressed: _load,
              )
            : null,
      ),
    );
  }
}

class _Spinner extends StatelessWidget {
  const _Spinner();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 24,
      height: 24,
      child: CircularProgressIndicator(
        strokeWidth: 1.5,
        color: DsColor.textFaint,
      ),
    );
  }
}
