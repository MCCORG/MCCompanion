import 'package:material_ui/material_ui.dart';
import '../theme/app_theme.dart';
import '../design/design.dart';
import '../layout/platform.dart';
import '../theme/app_tokens.dart';
import '../util/user_servers.dart';
import '../util/user_servers_storage.dart';
import '../l10n/app_localizations.dart';
import '../widgets/components/app_toast.dart';
import '../widgets/components/swipe_back.dart';
import '../layout/bar_inset.dart';

class ManageServersScreen extends StatefulWidget {
  final VoidCallback onBack;
  final VoidCallback onAddServer;
  final void Function(int index) onEditServer;
  final VoidCallback? onListChanged;
  final int? selectedIndex;

  const ManageServersScreen({
    super.key,
    required this.onBack,
    required this.onAddServer,
    required this.onEditServer,
    this.onListChanged,
    this.selectedIndex,
  });

  @override
  State<ManageServersScreen> createState() => ManageServersScreenState();
}

class ManageServersScreenState extends State<ManageServersScreen> {
  List<UserServer> _servers = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    final servers = await UserServersStorage.loadServers();
    if (mounted) {
      setState(() {
        _servers = servers;
        _loading = false;
      });
    }
  }

  Future<void> _reorderItem(int oldIndex, int newIndex) async {
    setState(() {
      final moved = _servers.removeAt(oldIndex);
      _servers.insert(newIndex, moved);
    });
    try {
      await UserServersStorage.saveServers(_servers);
    } catch (_) {
      _showListSaveFailed();
      await reload();
      return;
    }
    widget.onListChanged?.call();
  }

  void _showListSaveFailed() {
    if (!mounted) return;
    AppToast.show(
      context,
      message: AppLocalizations.of(context)!.serverListSaveFailed,
      icon: Icons.error_outline_rounded,
      color: AppTheme.error,
    );
  }

  Future<void> _deleteServer(int index) async {
    final loc = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.65),
      builder: (_) =>
          _ConfirmDeleteDialog(serverName: _servers[index].name, loc: loc),
    );
    if (confirmed == true) {
      try {
        await UserServersStorage.removeServer(index);
      } catch (_) {
        _showListSaveFailed();
        return;
      }
      await reload();
      widget.onListChanged?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;

    return SwipeBack(
      onBack: widget.onBack,
      child: Align(
        alignment: useClientLayout(context)
            ? Alignment.topCenter
            : Alignment.topLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: useClientLayout(context) ? 1000 : 760,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DsHeader(
                title: loc.manageServers,
                leading: useClientLayout(context)
                    ? DsIconButton(
                        icon: Icons.arrow_back_rounded,
                        size: 32,
                        tooltip: loc.featureLabelConnector,
                        onPressed: widget.onBack,
                      )
                    : null,
                actions: [
                  DsButton(
                    label: loc.addServer,
                    icon: Icons.add_rounded,
                    tone: DsButtonTone.neutral,
                    size: DsButtonSize.small,
                    onPressed: widget.onAddServer,
                  ),
                ],
              ),
              Expanded(
                child: _loading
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
                    ? _EmptyState(loc: loc, onAdd: widget.onAddServer)
                    : ReorderableListView.builder(
                        padding: EdgeInsets.fromLTRB(
                          useClientLayout(context)
                              ? DsSpace.xl
                              : DsSpace.gutter,
                          0,
                          useClientLayout(context)
                              ? DsSpace.xl
                              : DsSpace.gutter,
                          DsSpace.xxxl + BarInset.of(context),
                        ),
                        itemCount: _servers.length,
                        buildDefaultDragHandles: false,
                        onReorderItem: _reorderItem,
                        proxyDecorator: (child, index, animation) =>
                            Material(color: Colors.transparent, child: child),
                        itemBuilder: (_, i) => Padding(
                          key: ValueKey(
                            '${_servers[i].address}:${_servers[i].port}:$i',
                          ),
                          padding: EdgeInsets.only(
                            bottom: useClientLayout(context)
                                ? DsSpace.xxs
                                : DsSpace.sm,
                          ),
                          child: _ServerCard(
                            server: _servers[i],
                            index: i,
                            selected: widget.selectedIndex == i,
                            onEdit: () => widget.onEditServer(i),
                            onDelete: () => _deleteServer(i),
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AddEditServerScreen extends StatefulWidget {
  final int? editingIndex;
  final VoidCallback onSaved;
  final VoidCallback onCancel;
  final bool showClose;

  const AddEditServerScreen({
    super.key,
    required this.editingIndex,
    required this.onSaved,
    required this.onCancel,
    this.showClose = true,
  });

  @override
  State<AddEditServerScreen> createState() => _AddEditServerScreenState();
}

class _AddEditServerScreenState extends State<AddEditServerScreen> {
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _addressCtrl = TextEditingController();
  final TextEditingController _portCtrl = TextEditingController(text: '19132');
  final TextEditingController _descCtrl = TextEditingController();
  bool _loaded = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadIfEditing();
  }

  Future<void> _loadIfEditing() async {
    if (widget.editingIndex == null) {
      setState(() => _loaded = true);
      return;
    }
    final servers = await UserServersStorage.loadServers();
    if (!mounted) return;
    if (widget.editingIndex! < servers.length) {
      final s = servers[widget.editingIndex!];
      _nameCtrl.text = s.name;
      _addressCtrl.text = s.address;
      _portCtrl.text = s.port.toString();
      _descCtrl.text = s.description ?? '';
    }
    setState(() => _loaded = true);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _addressCtrl.dispose();
    _portCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;

    final loc = AppLocalizations.of(context)!;
    final name = _nameCtrl.text.trim();
    final address = _addressCtrl.text.trim();
    final port = int.tryParse(_portCtrl.text.trim());

    if (name.isEmpty || address.isEmpty) {
      AppToast.show(
        context,
        message: '${loc.serverNameLabel} & ${loc.addressLabel} are required',
        icon: Icons.warning_rounded,
        color: AppTheme.warning,
      );
      return;
    }
    if (port == null || port < 1 || port > 65535) {
      AppToast.show(
        context,
        message: loc.invalidPort,
        icon: Icons.error_outline_rounded,
        color: AppTheme.error,
      );
      return;
    }

    final server = UserServer(
      name: name,
      address: address,
      port: port,
      description: _descCtrl.text.trim().isEmpty ? null : _descCtrl.text.trim(),
    );

    setState(() => _saving = true);
    try {
      if (widget.editingIndex == null) {
        await UserServersStorage.addServer(server);
      } else {
        await UserServersStorage.updateServer(widget.editingIndex!, server);
      }
    } catch (error) {
      debugPrint('Failed to save server: $error');
      if (mounted) {
        AppToast.show(
          context,
          message: loc.serverSaveFailed,
          icon: Icons.error_outline_rounded,
          color: AppTheme.error,
        );
      }
      return;
    } finally {
      if (mounted) setState(() => _saving = false);
    }

    if (mounted) widget.onSaved();
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final isEditing = widget.editingIndex != null;

    return Column(
      children: [
        DsHeader(
          title: isEditing ? loc.editServer : loc.addServer,
          leading: widget.showClose && !useClientLayout(context)
              ? DsIconButton(
                  icon: Icons.close_rounded,
                  size: 36,
                  onPressed: widget.onCancel,
                )
              : null,
        ),

        Expanded(
          child: !_loaded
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
              : SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    useClientLayout(context) ? DsSpace.xl : DsSpace.gutter,
                    DsSpace.sm,
                    useClientLayout(context) ? DsSpace.xl : DsSpace.gutter,
                    DsSpace.xxxl + BarInset.of(context),
                  ),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: Column(
                        children: [
                          _Field(
                            controller: _nameCtrl,
                            label: loc.serverNameLabel,
                            hint: loc.serverNameExampleHint,
                            icon: Icons.label_rounded,
                            autofocus: true,
                          ),
                          const SizedBox(height: DsSpace.md),
                          _Field(
                            controller: _addressCtrl,
                            label: loc.addressLabel,
                            hint: loc.serverAddressExampleHint,
                            icon: Icons.dns_rounded,
                          ),
                          const SizedBox(height: DsSpace.md),
                          _Field(
                            controller: _portCtrl,
                            label: loc.portLabel,
                            icon: Icons.numbers_rounded,
                            keyboardType: TextInputType.number,
                          ),
                          const SizedBox(height: DsSpace.md),
                          _Field(
                            controller: _descCtrl,
                            label: loc.descriptionLabel,
                            hint: loc.serverDescriptionExampleHint,
                            icon: Icons.notes_rounded,
                            maxLines: 3,
                          ),
                          const SizedBox(height: DsSpace.xl),
                          if (useClientLayout(context))
                            Row(
                              children: [
                                if (widget.showClose) ...[
                                  Expanded(
                                    child: DsButton(
                                      label: loc.cancel,
                                      tone: DsButtonTone.quiet,
                                      expand: true,
                                      onPressed: widget.onCancel,
                                    ),
                                  ),
                                  const SizedBox(width: DsSpace.sm),
                                ],
                                Expanded(
                                  child: DsButton(
                                    label: isEditing ? loc.save : loc.addServer,
                                    icon: isEditing
                                        ? Icons.check_rounded
                                        : Icons.add_rounded,
                                    expand: true,
                                    busy: _saving,
                                    onPressed: _saving ? null : _save,
                                  ),
                                ),
                              ],
                            )
                          else
                            DsButton(
                              label: loc.save,
                              size: DsButtonSize.large,
                              expand: true,
                              onPressed: _saving ? null : _save,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  final AppLocalizations loc;
  final VoidCallback onAdd;
  const _EmptyState({required this.loc, required this.onAdd});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: DsEmptyState(
        icon: Icons.dns_rounded,
        title: loc.noSavedServers,
        message: loc.addServersHint,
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

class _ServerCard extends StatelessWidget {
  final UserServer server;
  final int index;
  final bool selected;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _ServerCard({
    required this.server,
    required this.index,
    this.selected = false,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    if (useClientLayout(context)) {
      return _DesktopServerRow(
        server: server,
        index: index,
        selected: selected,
        onEdit: onEdit,
        onDelete: onDelete,
      );
    }
    return Container(
      decoration: BoxDecoration(
        color: selected
            ? DsColor.accent.withValues(alpha: 0.08)
            : DsColor.surface,
        borderRadius: DsRadius.cardR,
        border: Border.all(color: selected ? DsColor.accent : DsColor.line),
      ),
      padding: const EdgeInsets.fromLTRB(
        DsSpace.sm,
        DsSpace.md,
        DsSpace.md,
        DsSpace.md,
      ),
      child: Row(
        children: [
          ReorderableDragStartListener(
            index: index,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: DsSpace.xs),
              child: Icon(
                Icons.drag_indicator_rounded,
                size: 20,
                color: DsColor.textFaint,
              ),
            ),
          ),
          const SizedBox(width: DsSpace.sm),
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: DsColor.accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(DsRadius.control - 2),
            ),
            child: Icon(Icons.dns_rounded, color: DsColor.accent, size: 18),
          ),
          const SizedBox(width: DsSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(server.name, style: DsType.bodyStrong),
                const SizedBox(height: DsSpace.xxs),
                Text('${server.address}:${server.port}', style: DsType.caption),
                if (server.description != null &&
                    server.description!.isNotEmpty) ...[
                  const SizedBox(height: DsSpace.xxs),
                  Text(server.description!, style: DsType.caption),
                ],
              ],
            ),
          ),
          const SizedBox(width: DsSpace.sm),
          DsIconButton(icon: Icons.edit_rounded, size: 36, onPressed: onEdit),
          const SizedBox(width: DsSpace.sm),
          DsIconButton(
            icon: Icons.delete_outline_rounded,
            size: 36,
            color: DsColor.danger,
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }
}

class _ConfirmDeleteDialog extends StatelessWidget {
  final String serverName;
  final AppLocalizations loc;

  const _ConfirmDeleteDialog({required this.serverName, required this.loc});

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 32),
      child: Container(
        decoration: BoxDecoration(
          color: AppTheme.surfaceRaised,
          borderRadius: AppRadius.large,
          border: Border.all(color: AppTheme.borderGray),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.4),
              blurRadius: 30,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: AppTheme.error.withValues(alpha: 0.12),
                borderRadius: AppRadius.large,
                border: Border.all(
                  color: AppTheme.error.withValues(alpha: 0.30),
                ),
              ),
              child: const Icon(
                Icons.delete_outline_rounded,
                color: AppTheme.error,
                size: 26,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              loc.deleteServer,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${loc.delete} "$serverName"?',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppTheme.textSecondary,
                fontSize: 14,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context, false),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.textSecondary,
                      side: const BorderSide(color: AppTheme.borderGray),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    child: Text(loc.cancel),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context, true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.error,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    child: Text(loc.delete),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String? hint;
  final IconData icon;
  final TextInputType? keyboardType;
  final int maxLines;
  final bool autofocus;

  const _Field({
    required this.controller,
    required this.label,
    required this.icon,
    this.hint,
    this.keyboardType,
    this.maxLines = 1,
    this.autofocus = false,
  });

  @override
  Widget build(BuildContext context) {
    return DsField(
      controller: controller,
      label: label,
      hint: hint,
      icon: icon,
      keyboardType: keyboardType,
      maxLines: maxLines,
      autofocus: autofocus,
    );
  }
}

class _DesktopServerRow extends StatefulWidget {
  final UserServer server;
  final int index;
  final bool selected;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _DesktopServerRow({
    required this.server,
    required this.index,
    required this.selected,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  State<_DesktopServerRow> createState() => _DesktopServerRowState();
}

class _DesktopServerRowState extends State<_DesktopServerRow> {
  bool _hover = false;
  bool _focus = false;

  @override
  Widget build(BuildContext context) {
    final server = widget.server;
    final selected = widget.selected;
    final loc = AppLocalizations.of(context)!;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: DsTapArea(
        onTap: widget.onEdit,
        onFocusChange: (focused) => setState(() => _focus = focused),
        child: AnimatedContainer(
          duration: DsDuration.fast,
          padding: const EdgeInsets.symmetric(
            horizontal: DsSpace.sm,
            vertical: DsSpace.sm + 2,
          ),
          decoration: BoxDecoration(
            color: selected
                ? DsColor.accent.withValues(alpha: 0.12)
                : _hover
                ? DsColor.text.withValues(alpha: 0.04)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              ReorderableDragStartListener(
                index: widget.index,
                child: MouseRegion(
                  cursor: SystemMouseCursors.grab,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: DsSpace.xs),
                    child: Icon(
                      Icons.drag_indicator_rounded,
                      size: 18,
                      color: _hover ? DsColor.textSoft : DsColor.textFaint,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: DsSpace.sm),
              Icon(
                Icons.dns_rounded,
                size: 18,
                color: selected ? DsColor.accent : DsColor.textFaint,
              ),
              const SizedBox(width: DsSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      server.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: DsType.bodyStrong,
                    ),
                    Text(
                      server.description != null &&
                              server.description!.isNotEmpty
                          ? '${server.address}:${server.port}  ·  ${server.description}'
                          : '${server.address}:${server.port}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: DsType.caption,
                    ),
                  ],
                ),
              ),
              AnimatedOpacity(
                duration: DsDuration.fast,
                opacity: _hover || _focus || selected ? 1 : 0.45,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: loc.editServer,
                      onPressed: widget.onEdit,
                      icon: Icon(
                        Icons.edit_outlined,
                        size: 18,
                        color: DsColor.textSoft,
                      ),
                    ),
                    IconButton(
                      tooltip: loc.remove,
                      onPressed: widget.onDelete,
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 18,
                        color: DsColor.danger,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
