import 'package:material_ui/material_ui.dart';

class ServerBanner extends StatelessWidget {
  const ServerBanner({
    super.key,
    required this.url,
    required this.radius,
    required this.cacheWidth,
    this.placeholder,
  });

  final String url;
  final BorderRadius radius;
  final int cacheWidth;
  final Color? placeholder;

  @override
  Widget build(BuildContext context) {
    Widget empty() => AspectRatio(
      aspectRatio: 468 / 60,
      child: placeholder == null
          ? const SizedBox.shrink()
          : ColoredBox(color: placeholder!),
    );

    return ClipRRect(
      borderRadius: radius,
      child: Image.network(
        url,
        width: double.infinity,
        cacheWidth: cacheWidth,
        fit: BoxFit.fitWidth,
        filterQuality: FilterQuality.none,
        frameBuilder: (_, child, frame, sync) =>
            frame == null && !sync ? empty() : child,
        errorBuilder: (_, _, _) =>
            placeholder == null ? const SizedBox.shrink() : empty(),
      ),
    );
  }
}
