import 'package:flutter/widgets.dart';
import 'package:share_plus/share_plus.dart';

Future<void> shareText(BuildContext context, String text) {
  final size = MediaQuery.sizeOf(context);
  Rect origin = Rect.fromCenter(
    center: Offset(size.width / 2, size.height / 2),
    width: 1,
    height: 1,
  );
  final box = context.findRenderObject();
  if (box is RenderBox && box.hasSize && !box.size.isEmpty) {
    origin = box.localToGlobal(Offset.zero) & box.size;
  }
  return SharePlus.instance
      .share(ShareParams(text: text, sharePositionOrigin: origin))
      .then((_) {});
}
