import 'package:material_ui/material_ui.dart';

import 'ds_tokens.dart';

class DsTapArea extends StatelessWidget {
  final VoidCallback? onTap;
  final double radius;
  final String? semanticLabel;
  final ValueChanged<bool>? onFocusChange;
  final Widget child;

  const DsTapArea({
    super.key,
    required this.onTap,
    required this.child,
    this.radius = 9,
    this.semanticLabel,
    this.onFocusChange,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          onFocusChange: onFocusChange,
          borderRadius: BorderRadius.circular(radius),
          hoverColor: Colors.transparent,
          splashColor: DsColor.accent.withValues(alpha: 0.08),
          highlightColor: Colors.transparent,
          focusColor: DsColor.accent.withValues(alpha: 0.14),
          child: child,
        ),
      ),
    );
  }
}
