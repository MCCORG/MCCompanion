import 'package:material_ui/material_ui.dart';

import '../../design/design.dart';
import 'client_models.dart';
import 'client_shortcuts.dart';
import 'client_sidebar.dart';

class ClientShell extends StatelessWidget {
  static const double narrowWidth = 960;

  final List<ClientNavGroup> groups;
  final List<ClientMenu> menus;
  final ClientNavItem profile;
  final String? activeId;
  final Widget content;
  final Widget rightDock;
  final Widget statusBar;
  final VoidCallback? onSettings;
  final VoidCallback? onToggleConsole;
  final VoidCallback? onDismiss;

  const ClientShell({
    super.key,
    required this.groups,
    required this.menus,
    required this.profile,
    required this.activeId,
    required this.content,
    required this.rightDock,
    required this.statusBar,
    this.onSettings,
    this.onToggleConsole,
    this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final shell = ColoredBox(
      color: DsColor.bg,
      child: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) => Row(
                  children: [
                    ClientSidebar(
                      groups: groups,
                      menus: menus,
                      profile: profile,
                      activeId: activeId,
                      compact: constraints.maxWidth < narrowWidth,
                    ),
                    Expanded(child: content),
                    rightDock,
                  ],
                ),
              ),
            ),
            statusBar,
          ],
        ),
      ),
    );

    return CallbackShortcuts(
      bindings: ClientShortcuts.bindings(
        items: [for (final group in groups) ...group.items],
        onSettings: onSettings,
        onToggleConsole: onToggleConsole,
        onDismiss: onDismiss,
      ),
      child: Focus(autofocus: true, child: shell),
    );
  }
}
