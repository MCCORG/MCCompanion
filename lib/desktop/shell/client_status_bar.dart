import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../design/design.dart';
import '../../l10n/app_localizations.dart';
import '../../services/distribution_service.dart';
import '../../services/region_detector.dart';
import '../../services/relay_service.dart';
import 'client_shortcuts.dart';

class ClientStatusBar extends StatelessWidget {
  static const double height = 34;

  final ValueListenable<bool> broadcasting;
  final ValueListenable<bool> consoleOpen;
  final String? serverName;
  final VoidCallback onToggleConsole;
  final VoidCallback onStop;

  const ClientStatusBar({
    super.key,
    required this.broadcasting,
    required this.consoleOpen,
    required this.serverName,
    required this.onToggleConsole,
    required this.onStop,
  });

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final small = DsType.caption.copyWith(fontSize: 12);
    return Container(
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: DsSpace.md),
      decoration: BoxDecoration(
        color: DsColor.surfaceQuiet,
        border: Border(top: BorderSide(color: DsColor.line)),
      ),
      child: ValueListenableBuilder<bool>(
        valueListenable: broadcasting,
        builder: (_, live, _) => Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: live ? DsColor.success : DsColor.textDisabled,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: DsSpace.sm),
            Flexible(
              child: Text(
                live && serverName != null && serverName!.isNotEmpty
                    ? l.statusBroadcastingTo(serverName!)
                    : l.statusReady,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: small.copyWith(
                  color: live ? DsColor.text : DsColor.textSoft,
                ),
              ),
            ),
            if (live) ...[
              const SizedBox(width: DsSpace.sm),
              _BarButton(
                icon: Icons.stop_rounded,
                label: l.stopBroadcasting,
                color: DsColor.danger,
                onTap: onStop,
              ),
            ],
            const Spacer(),
            ValueListenableBuilder<RelaySelection?>(
              valueListenable: RelayService.selection,
              builder: (_, _, _) => Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.settings_ethernet_rounded,
                    size: 13,
                    color: DsColor.textFaint,
                  ),
                  const SizedBox(width: DsSpace.xs + 1),
                  Text(RelayService.active.name, style: small),
                ],
              ),
            ),
            if (DistributionService.version.isNotEmpty) ...[
              const SizedBox(width: DsSpace.lg),
              Text('v${DistributionService.version}', style: small),
            ],
            const SizedBox(width: DsSpace.md),
            ValueListenableBuilder<bool>(
              valueListenable: consoleOpen,
              builder: (_, open, _) => Tooltip(
                message: '${l.console}  ${ClientShortcuts.consoleHint}',
                waitDuration: const Duration(milliseconds: 500),
                child: _BarButton(
                  icon: Icons.terminal_rounded,
                  label: l.console,
                  color: open ? DsColor.accent : DsColor.textSoft,
                  onTap: onToggleConsole,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BarButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _BarButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: DsSpace.sm,
            vertical: DsSpace.xs,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: DsSpace.xs + 1),
              Text(
                label,
                style: DsType.caption.copyWith(
                  fontSize: 12,
                  color: color,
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
