import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../design/design.dart';
import '../../l10n/app_localizations.dart';
import '../../services/snap_permission_service.dart';

class SnapPermissionDialog extends StatefulWidget {
  final String command;
  final Future<void> Function()? onDismissPermanently;

  const SnapPermissionDialog({
    super.key,
    required this.command,
    this.onDismissPermanently,
  });

  static Future<void> show(
    BuildContext context, {
    String? command,
    Future<void> Function()? onDismissPermanently,
  }) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => SnapPermissionDialog(
        command: command ?? SnapPermissionService.connectCommandFor(),
        onDismissPermanently: onDismissPermanently,
      ),
    );
  }

  @override
  State<SnapPermissionDialog> createState() => _SnapPermissionDialogState();
}

class _SnapPermissionDialogState extends State<SnapPermissionDialog> {
  bool _copied = false;
  bool _dismissing = false;
  Timer? _copiedResetTimer;

  @override
  void dispose() {
    _copiedResetTimer?.cancel();
    super.dispose();
  }

  Future<void> _copyCommand() async {
    await Clipboard.setData(ClipboardData(text: widget.command));
    if (!mounted) return;
    _copiedResetTimer?.cancel();
    setState(() => _copied = true);
    _copiedResetTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  Future<void> _dontShowAgain() async {
    if (_dismissing) return;
    setState(() => _dismissing = true);
    final dismiss =
        widget.onDismissPermanently ??
        SnapPermissionService.dismissNetworkManagerPrompt;
    await dismiss();
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    const tone = DsColor.info;

    return Dialog(
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Container(
          padding: const EdgeInsets.all(DsSpace.xl),
          decoration: BoxDecoration(
            color: DsColor.surface,
            borderRadius: DsRadius.cardR,
            border: Border.all(color: DsColor.tint(tone, 0.35)),
            boxShadow: [
              BoxShadow(
                color: DsColor.tint(tone, 0.12),
                blurRadius: 36,
                spreadRadius: 2,
              ),
            ],
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: DsColor.tint(tone, 0.14),
                    borderRadius: DsRadius.cardR,
                    border: Border.all(color: DsColor.tint(tone, 0.35)),
                  ),
                  child: const Icon(
                    Icons.terminal_rounded,
                    color: tone,
                    size: 26,
                  ),
                ),
                const SizedBox(height: DsSpace.lg),
                Text(
                  loc.snapNetworkManagerTitle,
                  textAlign: TextAlign.center,
                  style: DsType.title,
                ),
                const SizedBox(height: DsSpace.sm),
                Text(
                  loc.snapNetworkManagerBody,
                  textAlign: TextAlign.center,
                  style: DsType.label.copyWith(height: 1.55),
                ),
                const SizedBox(height: DsSpace.lg),
                Container(
                  padding: const EdgeInsets.fromLTRB(
                    DsSpace.md,
                    DsSpace.sm,
                    DsSpace.sm,
                    DsSpace.sm,
                  ),
                  decoration: BoxDecoration(
                    color: DsColor.inset,
                    borderRadius: DsRadius.controlR,
                    border: Border.all(color: DsColor.line),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: SelectableText(
                            widget.command,
                            style: DsType.mono.copyWith(color: DsColor.text),
                          ),
                        ),
                      ),
                      const SizedBox(width: DsSpace.sm),
                      DsButton(
                        label: _copied ? loc.serverCopied : loc.copyLabel,
                        icon: _copied
                            ? Icons.check_rounded
                            : Icons.copy_rounded,
                        tone: DsButtonTone.neutral,
                        size: DsButtonSize.small,
                        onPressed: _copyCommand,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: DsSpace.xl),
                DsButton(
                  label: loc.continueAnyway,
                  accent: tone,
                  expand: true,
                  onPressed: _dismissing
                      ? null
                      : () => Navigator.of(context).pop(),
                ),
                const SizedBox(height: DsSpace.xs),
                DsButton(
                  label: loc.snapNetworkManagerDontShowAgain,
                  tone: DsButtonTone.quiet,
                  size: DsButtonSize.small,
                  expand: true,
                  busy: _dismissing,
                  onPressed: _dontShowAgain,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
