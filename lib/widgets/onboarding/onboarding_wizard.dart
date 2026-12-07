import 'package:material_ui/material_ui.dart';
import '../../design/design.dart';
import '../../l10n/app_localizations.dart';
import '../../services/home_customization_service.dart';
import '../../services/theme_service.dart';
import '../landing/landing_customize_sheet.dart';

class AppThemePreset {
  final String id;
  final String label;
  final AccentPreset accent;
  final BgPreset bg;
  final CardPreset card;
  const AppThemePreset({
    required this.id,
    required this.label,
    required this.accent,
    required this.bg,
    required this.card,
  });
}

const List<AppThemePreset> themePresets = [
  AppThemePreset(
    id: 'default',
    label: 'MCCompanion',
    accent: AccentPreset(id: 'mcc', label: 'MCC', color: Color(0xFF2FC3CE)),
    bg: BgPreset(
      id: 'mcc',
      label: 'MCC',
      base: Color(0xFF07191E),
      tint: Color(0xFF0F3A44),
    ),
    card: CardPreset(id: 'mcc', label: 'MCC', color: Color(0xFF0E252C)),
  ),
  AppThemePreset(
    id: 'ocean',
    label: 'Ocean',
    accent: AccentPreset(id: 'cyan', label: 'Cyan', color: Color(0xFF06B6D4)),
    bg: BgPreset(
      id: 'navy',
      label: 'Navy',
      base: Color(0xFF080D1A),
      tint: Color(0xFF1E3A5F),
    ),
    card: CardPreset(id: 'navy', label: 'Navy', color: Color(0xFF0F2040)),
  ),
  AppThemePreset(
    id: 'forest',
    label: 'Forest',
    accent: AccentPreset(id: 'teal', label: 'Teal', color: Color(0xFF14B8A6)),
    bg: BgPreset(
      id: 'forest',
      label: 'Forest',
      base: Color(0xFF080F0D),
      tint: Color(0xFF14532D),
    ),
    card: CardPreset(id: 'forest', label: 'Forest', color: Color(0xFF0F2D1F)),
  ),
  AppThemePreset(
    id: 'galaxy',
    label: 'Galaxy',
    accent: AccentPreset(
      id: 'purple',
      label: 'Purple',
      color: Color(0xFF8B5CF6),
    ),
    bg: BgPreset(
      id: 'plum',
      label: 'Plum',
      base: Color(0xFF0E0812),
      tint: Color(0xFF4C1D95),
    ),
    card: CardPreset(id: 'plum', label: 'Plum', color: Color(0xFF2D1548)),
  ),
  AppThemePreset(
    id: 'sunset',
    label: 'Sunset',
    accent: AccentPreset(
      id: 'orange',
      label: 'Orange',
      color: Color(0xFFF97316),
    ),
    bg: BgPreset(
      id: 'coffee',
      label: 'Coffee',
      base: Color(0xFF100C08),
      tint: Color(0xFF78350F),
    ),
    card: CardPreset(id: 'coffee', label: 'Coffee', color: Color(0xFF2D1E0F)),
  ),
  AppThemePreset(
    id: 'rose',
    label: 'Rose',
    accent: AccentPreset(id: 'pink', label: 'Pink', color: Color(0xFFEC4899)),
    bg: BgPreset(
      id: 'crimson',
      label: 'Crimson',
      base: Color(0xFF120808),
      tint: Color(0xFF7F1D1D),
    ),
    card: CardPreset(id: 'crimson', label: 'Crimson', color: Color(0xFF3D1212)),
  ),
  AppThemePreset(
    id: 'midnight',
    label: 'Midnight',
    accent: AccentPreset(id: 'blue', label: 'Blue', color: Color(0xFF3B82F6)),
    bg: BgPreset(
      id: 'black',
      label: 'Dark',
      base: Color(0xFF080808),
      tint: Color(0xFF1F2937),
    ),
    card: CardPreset(id: 'slate', label: 'Slate', color: Color(0xFF283548)),
  ),
  AppThemePreset(
    id: 'neon',
    label: 'Neon',
    accent: AccentPreset(id: 'lime', label: 'Lime', color: Color(0xFFA3E635)),
    bg: BgPreset(
      id: 'black',
      label: 'Dark',
      base: Color(0xFF080808),
      tint: Color(0xFF1F2937),
    ),
    card: CardPreset(id: 'neutral', label: 'Neutral', color: Color(0xFF1C2033)),
  ),
];

class OnboardingWizard extends StatefulWidget {
  final VoidCallback onComplete;
  final VoidCallback onCustomize;
  const OnboardingWizard({
    super.key,
    required this.onComplete,
    required this.onCustomize,
  });

  @override
  State<OnboardingWizard> createState() => _OnboardingWizardState();
}

class _OnboardingWizardState extends State<OnboardingWizard> {
  int _step = 0;
  final int _totalSteps = 2;

  AppThemePreset _theme = themePresets[0];
  AppFeature? _navLeft = HomeCustomizationService.defaultNavLeft;
  AppFeature? _navRight = HomeCustomizationService.defaultNavRight;

  @override
  void initState() {
    super.initState();
    _navLeft = HomeCustomizationService.instance.navLeft;
    _navRight = HomeCustomizationService.instance.navRight;
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _applyThemeLive(themePresets[0]),
    );
  }

  void _applyThemeLive(AppThemePreset t) {
    ThemeService.instance.setAccentLive(t.accent);
    ThemeService.instance.setBgLive(t.bg);
    ThemeService.instance.setCardLive(t.card);
  }

  void _next() {
    if (_step < _totalSteps - 1) {
      setState(() => _step++);
    } else {
      _finish();
    }
  }

  void _back() {
    if (_step > 0) setState(() => _step--);
  }

  Future<void> _finish({bool customize = false}) async {
    await ThemeService.instance.saveAll();
    await HomeCustomizationService.instance.saveNavLeft(_navLeft);
    await HomeCustomizationService.instance.saveNavRight(_navRight);
    await HomeCustomizationService.instance.completeOnboarding();
    if (mounted) Navigator.of(context).pop();
    if (customize) {
      widget.onCustomize();
    } else {
      widget.onComplete();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(
        horizontal: DsSpace.gutter,
        vertical: DsSpace.xxl,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: Container(
          decoration: BoxDecoration(
            color: DsColor.surface,
            borderRadius: DsRadius.cardR,
            border: Border.all(color: DsColor.line),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(DsSpace.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _StepIndicator(current: _step, total: _totalSteps),
                const SizedBox(height: DsSpace.xl),
                AnimatedSwitcher(
                  duration: DsDuration.normal,
                  transitionBuilder: (child, anim) => FadeTransition(
                    opacity: anim,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0.04, 0),
                        end: Offset.zero,
                      ).animate(anim),
                      child: child,
                    ),
                  ),
                  child: KeyedSubtree(
                    key: ValueKey(_step),
                    child: _buildStep(context),
                  ),
                ),
                const SizedBox(height: DsSpace.xl),
                _buildFooter(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStep(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return switch (_step) {
      0 => _ThemeStep(
        selected: _theme,
        onChanged: (t) {
          setState(() => _theme = t);
          _applyThemeLive(t);
        },
      ),
      _ => _NavStep(
        navLeft: _navLeft,
        navRight: _navRight,
        onLeftChanged: (f) => setState(() => _navLeft = f),
        onRightChanged: (f) => setState(() => _navRight = f),
        l: l,
      ),
    };
  }

  Widget _buildFooter(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final isLast = _step == _totalSteps - 1;
    return Column(
      children: [
        Row(
          children: [
            if (_step > 0)
              DsButton(
                label: l.back,
                onPressed: _back,
                tone: DsButtonTone.quiet,
              ),
            const Spacer(),
            DsButton(label: isLast ? l.done : l.next, onPressed: _next),
          ],
        ),
        if (isLast) ...[
          const SizedBox(height: DsSpace.sm),
          DsButton(
            label: l.onboardingCustomizeDetail,
            onPressed: () => _finish(customize: true),
            tone: DsButtonTone.quiet,
            size: DsButtonSize.small,
          ),
        ],
      ],
    );
  }
}

class _StepIndicator extends StatelessWidget {
  final int current;
  final int total;
  const _StepIndicator({required this.current, required this.total});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(total, (i) {
        final active = i == current;
        return AnimatedContainer(
          duration: DsDuration.normal,
          margin: const EdgeInsets.symmetric(horizontal: DsSpace.xs),
          width: active ? 24 : 8,
          height: 8,
          decoration: BoxDecoration(
            color: active ? DsColor.accent : DsColor.lineStrong,
            borderRadius: DsRadius.pillR,
          ),
        );
      }),
    );
  }
}

class _StepTitle extends StatelessWidget {
  final String title;
  final String subtitle;
  const _StepTitle({required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: DsType.title),
        const SizedBox(height: DsSpace.xs),
        Text(subtitle, style: DsType.label),
      ],
    );
  }
}

class _ThemeStep extends StatelessWidget {
  final AppThemePreset selected;
  final ValueChanged<AppThemePreset> onChanged;
  const _ThemeStep({required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _StepTitle(
          title: l.onboardingThemeTitle,
          subtitle: l.onboardingThemeSubtitle,
        ),
        const SizedBox(height: DsSpace.lg),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: themePresets.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: DsSpace.sm,
            crossAxisSpacing: DsSpace.sm,
            childAspectRatio: 1.7,
          ),
          itemBuilder: (_, i) {
            final t = themePresets[i];
            return _ThemeTile(
              preset: t,
              selected: t.id == selected.id,
              onTap: () => onChanged(t),
            );
          },
        ),
      ],
    );
  }
}

class _ThemeTile extends StatelessWidget {
  final AppThemePreset preset;
  final bool selected;
  final VoidCallback onTap;
  const _ThemeTile({
    required this.preset,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final accent = preset.accent.color;
    final card = preset.card.color;
    final onAccent = accent.computeLuminance() > 0.45
        ? Colors.black
        : Colors.white;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: DsRadius.controlR,
        child: DsHover(
          borderRadius: DsRadius.controlR,
          child: AnimatedContainer(
            duration: DsDuration.fast,
            decoration: BoxDecoration(
              color: preset.bg.base,
              borderRadius: DsRadius.controlR,
              border: Border.all(
                color: selected ? accent : DsColor.line,
                width: selected ? 2 : 1,
              ),
            ),
            padding: const EdgeInsets.all(DsSpace.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _MiniCard(bg: card, accent: accent),
                    const SizedBox(width: DsSpace.xs),
                    _MiniCard(bg: card, accent: accent, wide: true),
                    const Spacer(),
                    if (selected)
                      Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: accent,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.check_rounded,
                          color: onAccent,
                          size: 12,
                        ),
                      ),
                  ],
                ),
                const Spacer(),
                Container(
                  width: 28,
                  height: 4,
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: DsRadius.pillR,
                  ),
                ),
                const SizedBox(height: DsSpace.xs),
                Text(
                  preset.label,
                  style: DsType.caption.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniCard extends StatelessWidget {
  final Color bg;
  final Color accent;
  final bool wide;
  const _MiniCard({required this.bg, required this.accent, this.wide = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: wide ? 36 : 18,
      height: 22,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(DsSpace.xs),
      ),
      padding: const EdgeInsets.all(3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 2,
            width: wide ? 18 : 8,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.8),
              borderRadius: DsRadius.pillR,
            ),
          ),
          const SizedBox(height: 2),
          Container(
            height: 2,
            width: wide ? 26 : 12,
            color: Colors.white.withValues(alpha: 0.2),
          ),
        ],
      ),
    );
  }
}

class _NavStep extends StatelessWidget {
  final AppFeature? navLeft;
  final AppFeature? navRight;
  final ValueChanged<AppFeature?> onLeftChanged;
  final ValueChanged<AppFeature?> onRightChanged;
  final AppLocalizations l;
  const _NavStep({
    required this.navLeft,
    required this.navRight,
    required this.onLeftChanged,
    required this.onRightChanged,
    required this.l,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _StepTitle(
          title: l.onboardingNavTitle,
          subtitle: l.onboardingNavSubtitle,
        ),
        const SizedBox(height: DsSpace.lg),
        _NavPreview(left: navLeft, right: navRight, l: l),
        const SizedBox(height: DsSpace.lg),
        LandingNavEditor(
          label: l.onboardingNavLeftLabel,
          selected: navLeft,
          onChanged: onLeftChanged,
        ),
        const SizedBox(height: DsSpace.md),
        LandingNavEditor(
          label: l.onboardingNavRightLabel,
          selected: navRight,
          onChanged: onRightChanged,
        ),
      ],
    );
  }
}

class _NavPreview extends StatelessWidget {
  final AppFeature? left;
  final AppFeature? right;
  final AppLocalizations l;
  const _NavPreview({required this.left, required this.right, required this.l});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: DsColor.inset,
        borderRadius: DsRadius.cardR,
        border: Border.all(color: DsColor.line),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: DsSpace.md,
        vertical: DsSpace.md,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _NavItem(
            icon: Icons.dns_rounded,
            label: AppFeature.partners.label(l),
          ),
          _slot(left),
          _NavItem(
            icon: Icons.electrical_services_rounded,
            label: l.onboardingNavPreviewConnector,
            active: true,
          ),
          _slot(right),
          _NavItem(
            icon: Icons.person_rounded,
            label: l.onboardingNavPreviewProfile,
          ),
        ],
      ),
    );
  }

  Widget _slot(AppFeature? feature) {
    if (feature == null) {
      return _NavItem(
        icon: Icons.remove_rounded,
        label: l.onboardingNavPreviewEmpty,
      );
    }
    return _NavItem(
      icon: _iconFor(feature),
      label: feature.label(l),
      color: Color(feature.colorValue),
    );
  }

  IconData _iconFor(AppFeature f) => switch (f) {
    AppFeature.partners => Icons.dns_rounded,
    AppFeature.lookup => Icons.search_rounded,
    AppFeature.tracker => Icons.monitor_heart_rounded,
    AppFeature.connector => Icons.electrical_services_rounded,
  };
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final Color? color;
  const _NavItem({
    required this.icon,
    required this.label,
    this.active = false,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final c = active ? DsColor.accent : (color ?? DsColor.textFaint);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 22, color: c),
        const SizedBox(height: DsSpace.xs),
        Text(
          label,
          style: DsType.caption.copyWith(
            color: c,
            fontSize: 10,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ],
    );
  }
}
