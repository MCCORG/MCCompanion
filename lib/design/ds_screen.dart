import 'package:material_ui/material_ui.dart';
import '../layout/platform.dart';

import 'ds_tokens.dart';

class DsHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? leading;
  final List<Widget> actions;

  const DsHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    final desktop = useClientLayout(context);
    return Container(
      constraints: desktop ? const BoxConstraints(minHeight: 64) : null,
      margin: desktop ? const EdgeInsets.only(bottom: DsSpace.lg) : null,
      decoration: desktop
          ? BoxDecoration(
              border: Border(bottom: BorderSide(color: DsColor.line)),
            )
          : null,
      padding: desktop
          ? const EdgeInsets.symmetric(
              horizontal: DsSpace.xl,
              vertical: DsSpace.sm,
            )
          : const EdgeInsets.fromLTRB(
              DsSpace.gutter,
              DsSpace.md,
              DsSpace.gutter,
              DsSpace.lg,
            ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: DsSpace.md)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: desktop
                      ? DsType.title.copyWith(fontSize: 18)
                      : DsType.title,
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: DsSpace.xxs),
                  Text(subtitle!, style: DsType.caption),
                ],
              ],
            ),
          ),
          for (final action in actions) ...[
            const SizedBox(width: DsSpace.sm),
            action,
          ],
        ],
      ),
    );
  }
}
