import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import '../theme/app_theme.dart';

class SkinBodyFromUrl extends StatefulWidget {
  final String textureUrl;
  final double height;

  const SkinBodyFromUrl({
    super.key,
    required this.textureUrl,
    required this.height,
  });

  @override
  State<SkinBodyFromUrl> createState() => _SkinBodyFromUrlState();
}

class _SkinBodyFromUrlState extends State<SkinBodyFromUrl> {
  ui.Image? _image;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(SkinBodyFromUrl old) {
    super.didUpdateWidget(old);
    if (old.textureUrl != widget.textureUrl) _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _image = null;
    });
    try {
      final resp = await http
          .get(
            Uri.parse(widget.textureUrl),
            headers: {'User-Agent': 'MCCompanionApp/1.0'},
          )
          .timeout(const Duration(seconds: 10));
      if (!mounted) return;
      final codec = await ui.instantiateImageCodec(resp.bodyBytes);
      final frame = await codec.getNextFrame();
      if (mounted) {
        setState(() {
          _image = frame.image;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.height;
    final w = h / 2.0;
    if (_loading) {
      return SizedBox(
        width: w,
        height: h,
        child: Center(
          child: CircularProgressIndicator(
            color: AppTheme.accent,
            strokeWidth: 2,
          ),
        ),
      );
    }
    if (_image == null) {
      return SizedBox(
        width: w,
        height: h,
        child: Center(
          child: Icon(Icons.person, color: AppTheme.textMuted, size: 28),
        ),
      );
    }
    return CustomPaint(size: Size(w, h), painter: SkinBodyPainter(_image!));
  }
}

class SkinBodyPainter extends CustomPainter {
  final ui.Image image;
  SkinBodyPainter(this.image);

  @override
  void paint(Canvas canvas, Size size) {
    final sc = image.width / 64.0;
    final px = size.width / 16.0;

    final is64x64 = image.height >= 64;

    final paint = Paint()
      ..filterQuality = FilterQuality.none
      ..isAntiAlias = false;

    void draw(
      double dx,
      double dy,
      double dw,
      double dh,
      double sx,
      double sy,
      double sw,
      double sh,
    ) {
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(sx * sc, sy * sc, sw * sc, sh * sc),
        Rect.fromLTWH(dx * px, dy * px, dw * px, dh * px),
        paint,
      );
    }

    draw(4, 0, 8, 8, 8, 8, 8, 8);
    draw(4, 0, 8, 8, 40, 8, 8, 8);

    draw(4, 8, 8, 12, 20, 20, 8, 12);
    if (is64x64) draw(4, 8, 8, 12, 20, 36, 8, 12);

    draw(0, 8, 4, 12, 44, 20, 4, 12);
    if (is64x64) draw(0, 8, 4, 12, 44, 36, 4, 12);

    draw(12, 8, 4, 12, is64x64 ? 36 : 44, is64x64 ? 52 : 20, 4, 12);
    if (is64x64) draw(12, 8, 4, 12, 52, 52, 4, 12);

    draw(4, 20, 4, 12, 4, 20, 4, 12);
    if (is64x64) draw(4, 20, 4, 12, 4, 36, 4, 12);
    draw(8, 20, 4, 12, is64x64 ? 20 : 4, is64x64 ? 52 : 20, 4, 12);
    if (is64x64) draw(8, 20, 4, 12, 4, 52, 4, 12);
  }

  @override
  bool shouldRepaint(SkinBodyPainter old) => old.image != image;
}
