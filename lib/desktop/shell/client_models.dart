import 'package:material_ui/material_ui.dart';

class ClientNavItem {
  final String id;
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final int badge;

  const ClientNavItem({
    required this.id,
    required this.icon,
    required this.label,
    required this.onTap,
    this.badge = 0,
  });
}

class ClientNavGroup {
  final String label;
  final List<ClientNavItem> items;

  const ClientNavGroup({required this.label, required this.items});
}

class ClientMenuEntry {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String? hint;

  const ClientMenuEntry({
    required this.icon,
    required this.label,
    required this.onTap,
    this.hint,
  });
}

class ClientMenu {
  final String id;
  final IconData icon;
  final String label;
  final List<ClientMenuEntry> entries;

  const ClientMenu({
    required this.id,
    required this.icon,
    required this.label,
    required this.entries,
  });
}
