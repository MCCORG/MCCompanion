import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../design/design.dart';
import '../services/region_detector.dart';
import '../services/relay_service.dart';
import '../services/connectivity_checker.dart';
import '../services/snap_permission_service.dart';
import '../widgets/dialogs/connectivity_warning_dialog.dart';
import '../widgets/dialogs/snap_permission_dialog.dart';
import '../l10n/app_localizations.dart';
import '../widgets/components/animated_wordmark.dart';
import 'app_shell.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late final AnimationController _intro;
  late final AnimationController _ambient;

  RelaySelection? _detectedRelay;
  ConnectivityCheckResult? _connectivityResult;
  bool _showSnapPermissionPrompt = false;

  @override
  void initState() {
    super.initState();
    _intro = AnimationController(
      duration: const Duration(milliseconds: 1600),
      vsync: this,
    )..forward();
    _ambient = AnimationController(
      duration: const Duration(seconds: 6),
      vsync: this,
    )..repeat();
    _startSequence();
  }

  @override
  void dispose() {
    _intro.dispose();
    _ambient.dispose();
    super.dispose();
  }

  Future<void> _startSequence() async {
    await Future.wait([
      RegionDetector.resolve()
          .then((relay) {
            _detectedRelay = relay;
            RelayService.setRelay(relay);
          })
          .catchError((_) {}),
      ConnectivityChecker.check().then((result) {
        _connectivityResult = result;
      }),
      SnapPermissionService.shouldShowNetworkManagerPrompt()
          .then((show) {
            _showSnapPermissionPrompt = show;
          })
          .catchError((_) {}),
      Future.delayed(const Duration(milliseconds: 2000)),
    ]);

    if (!mounted) return;

    if (_showSnapPermissionPrompt) {
      await SnapPermissionDialog.show(context);
      if (!mounted) return;
    }

    if (_connectivityResult != null) {
      await ConnectivityWarningDialog.showIfNeeded(
        context,
        _connectivityResult!,
      );
      if (!mounted) return;
    }

    _navigateToHome();
  }

  void _navigateToHome() {
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (_, animation, _) =>
            AppShell(initialRelay: _detectedRelay),
        transitionsBuilder: (_, animation, _, child) => FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween(begin: 1.03, end: 1.0).animate(
              CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
            ),
            child: child,
          ),
        ),
        transitionDuration: const Duration(milliseconds: 600),
      ),
    );
  }

  Animation<double> _interval(double begin, double end) => CurvedAnimation(
    parent: _intro,
    curve: Interval(begin, end, curve: Curves.easeOutCubic),
  );

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final accent = DsColor.accent;
    final labels = [
      l.featureLabelConnector,
      l.featureLabelPartners,
      l.featureLabelTracker,
      l.featureLabelLookup,
    ];

    return Scaffold(
      backgroundColor: DsColor.bg,
      body: Stack(
        fit: StackFit.expand,
        children: [
          FadeTransition(
            opacity: _interval(0, 0.6),
            child: AnimatedBuilder(
              animation: _ambient,
              builder: (context, _) => CustomPaint(
                painter: _AmbientPainter(
                  t: _ambient.value,
                  accent: accent,
                  line: DsColor.line,
                ),
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                const Spacer(flex: 5),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: DsSpace.xxl),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: const AnimatedWordmark(
                      asset: 'assets/images/logo.png',
                    ),
                  ),
                ),
                const SizedBox(height: DsSpace.xxl),
                FadeTransition(
                  opacity: _interval(0.45, 0.8),
                  child: _BlockLoader(animation: _ambient, color: accent),
                ),
                const Spacer(flex: 4),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    DsSpace.lg,
                    0,
                    DsSpace.lg,
                    DsSpace.xl,
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    spacing: DsSpace.sm,
                    runSpacing: DsSpace.sm,
                    children: [
                      for (var i = 0; i < labels.length; i++)
                        _FeaturePill(
                          label: labels[i],
                          animation: _interval(
                            0.55 + i * 0.08,
                            0.85 + i * 0.05,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FeaturePill extends StatelessWidget {
  final String label;
  final Animation<double> animation;

  const _FeaturePill({required this.label, required this.animation});

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, 0.6),
          end: Offset.zero,
        ).animate(animation),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: DsSpace.md,
            vertical: DsSpace.xs + 2,
          ),
          decoration: BoxDecoration(
            color: DsColor.surface.withValues(alpha: 0.6),
            borderRadius: DsRadius.pillR,
            border: Border.all(color: DsColor.line),
          ),
          child: Text(
            label,
            style: DsType.caption.copyWith(
              color: DsColor.textSoft,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _BlockLoader extends StatelessWidget {
  final Animation<double> animation;
  final Color color;

  const _BlockLoader({required this.animation, required this.color});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final phase = (animation.value * 6) % 1;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Builder(
                builder: (context) {
                  final v =
                      (math.sin((phase - i * 0.18) * 2 * math.pi) + 1) / 2;
                  return Transform.translate(
                    offset: Offset(0, -4 * v),
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.35 + 0.65 * v),
                        borderRadius: BorderRadius.circular(1.5),
                      ),
                    ),
                  );
                },
              ),
            ],
          ],
        );
      },
    );
  }
}

class _AmbientPainter extends CustomPainter {
  final double t;
  final Color accent;
  final Color line;

  _AmbientPainter({required this.t, required this.accent, required this.line});

  static final _blocks = List.generate(18, (i) {
    final r = math.Random(i * 7919 + 13);
    return (
      x: r.nextDouble(),
      y: r.nextDouble(),
      size: 4.0 + r.nextDouble() * 8,
      speed: 0.4 + r.nextDouble() * 0.8,
      alpha: 0.05 + r.nextDouble() * 0.12,
    );
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.44);
    final breathe = (math.sin(t * 2 * math.pi) + 1) / 2;
    final radius = size.shortestSide * (0.75 + 0.08 * breathe);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            accent.withValues(alpha: 0.16 + 0.05 * breathe),
            accent.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );

    final grid = Paint()
      ..color = line.withValues(alpha: line.a * 0.5)
      ..strokeWidth = 1;
    const step = 32.0;
    final fade = Rect.fromCircle(center: center, radius: radius);
    canvas.saveLayer(fade, Paint());
    canvas.clipRect(fade);
    for (var x = center.dx % step; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (var y = center.dy % step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    canvas.drawRect(
      fade,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = RadialGradient(
          colors: [Colors.white, Colors.white.withValues(alpha: 0)],
        ).createShader(fade),
    );
    canvas.restore();

    for (final b in _blocks) {
      final y = (b.y - t * b.speed * 0.25) % 1.0;
      final edge = math.min(y, 1 - y) * 6;
      final a = b.alpha * edge.clamp(0.0, 1.0);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(b.x * size.width, y * size.height),
            width: b.size,
            height: b.size,
          ),
          Radius.circular(b.size * 0.2),
        ),
        Paint()..color = accent.withValues(alpha: a),
      );
    }
  }

  @override
  bool shouldRepaint(_AmbientPainter old) =>
      old.t != t || old.accent != accent || old.line != line;
}
