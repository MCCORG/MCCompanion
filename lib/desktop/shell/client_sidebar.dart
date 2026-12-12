import 'package:material_ui/material_ui.dart';

import '../../design/design.dart';
import 'client_models.dart';
import 'client_shortcuts.dart';

class ClientSidebar extends StatelessWidget {
  static const double width = 224;
  static const double compactWidth = 64;

  final List<ClientNavGroup> groups;
  final List<ClientMenu> menus;
  final ClientNavItem profile;
  final String? activeId;
  final bool compact;

  const ClientSidebar({
    super.key,
    required this.groups,
    required this.menus,
    required this.profile,
    required this.activeId,
    required this.compact,
  });

  @override
  Widget build(BuildContext context) {
    var index = 0;
    return AnimatedContainer(
      duration: DsDuration.normal,
      curve: Curves.easeOutCubic,
      width: compact ? compactWidth : width,
      decoration: BoxDecoration(
        color: DsColor.surfaceQuiet,
        border: Border(right: BorderSide(color: DsColor.line)),
      ),
      child: CustomScrollView(
        slivers: [
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? DsSpace.sm + 2 : DsSpace.md,
                vertical: DsSpace.md,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Brand(compact: compact),
                  const SizedBox(height: DsSpace.md),
                  for (final group in groups) ...[
                    _GroupLabel(label: group.label, compact: compact),
                    for (final item in group.items)
                      _NavRow(
                        icon: item.icon,
                        label: item.label,
                        active: item.id == activeId,
                        badge: item.badge,
                        compact: compact,
                        hint: ClientShortcuts.itemHint(index++),
                        onTap: item.onTap,
                      ),
                    const SizedBox(height: DsSpace.md),
                  ],
                  const Spacer(),
                  for (final menu in menus)
                    _MenuRow(
                      menu: menu,
                      active: menu.id == activeId,
                      compact: compact,
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: DsSpace.sm),
                    child: Divider(height: 1, color: DsColor.line),
                  ),
                  _NavRow(
                    icon: profile.icon,
                    label: profile.label,
                    active: profile.id == activeId,
                    badge: profile.badge,
                    compact: compact,
                    onTap: profile.onTap,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Brand extends StatelessWidget {
  final bool compact;

  const _Brand({required this.compact});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 36,
      child: Align(
        alignment: compact ? Alignment.center : Alignment.centerLeft,
        child: Padding(
          padding: EdgeInsets.only(left: compact ? 0 : DsSpace.sm),
          child: compact
              ? Text(
                  'M',
                  style: DsType.title.copyWith(
                    color: DsColor.accent,
                    fontWeight: FontWeight.w900,
                  ),
                )
              : Image.asset(
                  'assets/images/logo.png',
                  height: 17,
                  errorBuilder: (_, _, _) => Text(
                    'MCCompanion',
                    style: DsType.bodyStrong.copyWith(color: DsColor.accent),
                  ),
                ),
        ),
      ),
    );
  }
}

class _GroupLabel extends StatelessWidget {
  final String label;
  final bool compact;

  const _GroupLabel({required this.label, required this.compact});

  @override
  Widget build(BuildContext context) {
    if (compact) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: DsSpace.xs),
        child: Divider(height: 1, color: DsColor.line),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        DsSpace.sm + 2,
        DsSpace.xs,
        DsSpace.sm,
        DsSpace.xs + 2,
      ),
      child: Text(
        label.toUpperCase(),
        style: DsType.caption.copyWith(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}

class _NavRow extends StatefulWidget {
  final IconData icon;
  final String label;
  final bool active;
  final int badge;
  final bool compact;
  final String? hint;
  final VoidCallback onTap;
  final Widget? trailing;

  const _NavRow({
    required this.icon,
    required this.label,
    required this.active,
    required this.compact,
    required this.onTap,
    this.badge = 0,
    this.hint,
    this.trailing,
  });

  @override
  State<_NavRow> createState() => _NavRowState();
}

class _NavRowState extends State<_NavRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.active;
    final color = active ? DsColor.accent : DsColor.textSoft;
    final row = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: DsDuration.fast,
          height: 36,
          margin: const EdgeInsets.symmetric(vertical: 1),
          padding: EdgeInsets.symmetric(
            horizontal: widget.compact ? 0 : DsSpace.sm + 2,
          ),
          decoration: BoxDecoration(
            color: active
                ? DsColor.accent.withValues(alpha: 0.13)
                : _hover
                ? DsColor.text.withValues(alpha: 0.05)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Row(
            mainAxisAlignment: widget.compact
                ? MainAxisAlignment.center
                : MainAxisAlignment.start,
            children: [
              Badge(
                isLabelVisible: widget.badge > 0,
                smallSize: 8,
                backgroundColor: DsColor.danger,
                child: Icon(widget.icon, size: 19, color: color),
              ),
              if (!widget.compact) ...[
                const SizedBox(width: DsSpace.md - 1),
                Expanded(
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: DsType.label.copyWith(
                      color: active ? DsColor.text : DsColor.textSoft,
                      fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ),
                if (widget.trailing != null) widget.trailing!,
              ],
            ],
          ),
        ),
      ),
    );
    final tip = widget.hint == null
        ? widget.label
        : '${widget.label}  ${widget.hint}';
    if (!widget.compact && widget.hint == null) return row;
    return Tooltip(
      message: tip,
      waitDuration: const Duration(milliseconds: 500),
      preferBelow: false,
      child: row,
    );
  }
}

class _MenuRow extends StatelessWidget {
  final ClientMenu menu;
  final bool active;
  final bool compact;

  const _MenuRow({
    required this.menu,
    required this.active,
    required this.compact,
  });

  @override
  Widget build(BuildContext context) {
    return MenuAnchor(
      alignmentOffset: const Offset(DsSpace.sm, 0),
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(DsColor.surface),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(vertical: DsSpace.xs + 2),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: DsColor.lineStrong),
          ),
        ),
        elevation: const WidgetStatePropertyAll(12),
      ),
      menuChildren: [
        for (final entry in menu.entries)
          MenuItemButton(
            leadingIcon: Icon(entry.icon, size: 17, color: DsColor.textSoft),
            trailingIcon: entry.hint == null
                ? null
                : Text(entry.hint!, style: DsType.caption),
            style: ButtonStyle(
              minimumSize: const WidgetStatePropertyAll(Size(220, 38)),
              padding: const WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: DsSpace.md + 2),
              ),
              textStyle: WidgetStatePropertyAll(DsType.label),
              foregroundColor: WidgetStatePropertyAll(DsColor.text),
            ),
            onPressed: entry.onTap,
            child: Text(entry.label),
          ),
      ],
      builder: (context, controller, _) => _NavRow(
        icon: menu.icon,
        label: menu.label,
        active: active || controller.isOpen,
        compact: compact,
        onTap: () => controller.isOpen ? controller.close() : controller.open(),
        trailing: Icon(
          Icons.chevron_right_rounded,
          size: 16,
          color: DsColor.textFaint,
        ),
      ),
    );
  }
}
