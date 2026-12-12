import 'package:material_ui/material_ui.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import '../../l10n/app_localizations.dart';
import '../../services/home_customization_service.dart';
import '../../services/theme_service.dart';
import '../../design/design.dart';
import '../../layout/bar_inset.dart';

class LandingColorSwatch {
  final Color color;
  final Gradient? gradient;
  final bool isSelected;
  final VoidCallback onTap;
  const LandingColorSwatch({
    required this.color,
    this.gradient,
    required this.isSelected,
    required this.onTap,
  });
}

class _SwatchDot extends StatelessWidget {
  final Color? color;
  final Gradient? gradient;
  final bool selected;
  final VoidCallback onTap;
  final Widget? child;
  final String? tooltip;

  const _SwatchDot({
    this.color,
    this.gradient,
    required this.selected,
    required this.onTap,
    this.child,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    final dot = GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: DsDuration.normal,
        width: 40,
        height: 40,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? DsColor.text : Colors.transparent,
            width: 2,
          ),
        ),
        child: Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: gradient == null ? color : null,
            gradient: gradient,
            border: Border.all(color: DsColor.lineStrong),
          ),
          child: Center(
            child:
                child ??
                AnimatedScale(
                  scale: selected ? 1 : 0,
                  duration: DsDuration.normal,
                  child: Icon(
                    Icons.check_rounded,
                    size: 16,
                    color: _onColor(color ?? DsColor.surface),
                  ),
                ),
          ),
        ),
      ),
    );
    return tooltip == null ? dot : Tooltip(message: tooltip!, child: dot);
  }
}

Color _onColor(Color c) =>
    c.computeLuminance() > 0.5 ? Colors.black87 : Colors.white;

const _rainbow = SweepGradient(
  colors: [
    Color(0xFFFF5252),
    Color(0xFFFFD740),
    Color(0xFF69F0AE),
    Color(0xFF40C4FF),
    Color(0xFFE040FB),
    Color(0xFFFF5252),
  ],
);

class LandingColorPickerSection extends StatelessWidget {
  final String label;
  final Color currentColor;
  final List<LandingColorSwatch> presets;
  final VoidCallback onPickCustom;
  final bool customActive;
  final Widget? footer;

  const LandingColorPickerSection({
    super.key,
    required this.label,
    required this.currentColor,
    required this.presets,
    required this.onPickCustom,
    this.customActive = false,
    this.footer,
  });

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return _Section(
      title: label,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: DsSpace.xs,
            runSpacing: DsSpace.xs,
            children: [
              ...presets.map(
                (s) => _SwatchDot(
                  color: s.color,
                  gradient: s.gradient,
                  selected: s.isSelected,
                  onTap: s.onTap,
                ),
              ),
              _SwatchDot(
                gradient: customActive ? null : _rainbow,
                color: customActive ? currentColor : null,
                selected: customActive,
                onTap: onPickCustom,
                tooltip: l.colorSwatchCustom,
                child: Icon(
                  Icons.colorize_rounded,
                  size: 16,
                  color: customActive ? _onColor(currentColor) : Colors.white,
                ),
              ),
            ],
          ),
          if (footer != null) ...[const SizedBox(height: DsSpace.md), footer!],
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;

  const _Section({
    required this.title,
    this.subtitle,
    this.trailing,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return DsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title.toUpperCase(),
                      style: DsType.caption.copyWith(
                        color: DsColor.textSoft,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: DsSpace.xxs),
                      Text(subtitle!, style: DsType.caption),
                    ],
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: DsSpace.md),
          child,
        ],
      ),
    );
  }
}

class _OpacitySlider extends StatelessWidget {
  final String label;
  final double value;
  final double min;
  final int divisions;
  final Color color;
  final ValueChanged<double> onChanged;

  const _OpacitySlider({
    required this.label,
    required this.value,
    required this.min,
    required this.divisions,
    required this.color,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final solid = color.withValues(alpha: 1);
    return Container(
      padding: const EdgeInsets.fromLTRB(
        DsSpace.md,
        DsSpace.sm,
        DsSpace.md,
        DsSpace.xs,
      ),
      decoration: BoxDecoration(
        color: DsColor.inset,
        borderRadius: DsRadius.controlR,
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: Text(label, style: DsType.label)),
              Text('${(value * 100).round()}%', style: DsType.mono),
            ],
          ),
          SliderTheme(
            data: SliderThemeData(
              trackHeight: 6,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 9),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 18),
              activeTrackColor: solid.withValues(alpha: value),
              inactiveTrackColor: DsColor.line,
              thumbColor: solid,
              overlayColor: solid.withValues(alpha: 0.15),
            ),
            child: Slider(
              value: value,
              min: min,
              max: 1.0,
              divisions: divisions,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final String label;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  const _Pill({
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: DsDuration.fast,
        padding: const EdgeInsets.symmetric(
          horizontal: DsSpace.md,
          vertical: DsSpace.sm,
        ),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.16) : DsColor.inset,
          borderRadius: DsRadius.pillR,
          border: Border.all(
            color: selected ? color.withValues(alpha: 0.7) : DsColor.line,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selected) ...[
              Icon(Icons.check_rounded, size: 14, color: color),
              const SizedBox(width: DsSpace.xs),
            ],
            Text(
              label,
              style: DsType.label.copyWith(
                color: selected ? color : DsColor.textSoft,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class LandingNavEditor extends StatelessWidget {
  final String label;
  final AppFeature? selected;
  final void Function(AppFeature?) onChanged;

  const LandingNavEditor({
    super.key,
    required this.label,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final options = AppFeature.values
        .where((f) => !HomeCustomizationService.navSlotBlacklist.contains(f))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: DsType.label),
        const SizedBox(height: DsSpace.sm),
        DsHScroll(
          child: Row(
            children: [
              _Pill(
                label: l.none,
                selected: selected == null,
                color: DsColor.textSoft,
                onTap: () => onChanged(null),
              ),
              for (final f in options) ...[
                const SizedBox(width: DsSpace.sm),
                _Pill(
                  label: f.label(l),
                  selected: f == selected,
                  color: Color(f.colorValue),
                  onTap: () => onChanged(f),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _LivePreview extends StatelessWidget {
  final Color accent;
  final Gradient background;
  final Color card;
  final Color text;

  const _LivePreview({
    required this.accent,
    required this.background,
    required this.card,
    required this.text,
    this.desktop = false,
  });

  final bool desktop;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final soft = Color.lerp(text, Colors.black, 0.12)!;
    final muted = Color.lerp(text, Colors.black, 0.30)!;
    return AnimatedContainer(
      duration: DsDuration.normal,
      height: 148,
      padding: const EdgeInsets.all(DsSpace.lg),
      decoration: BoxDecoration(
        gradient: background,
        borderRadius: DsRadius.cardR,
        border: Border.all(color: DsColor.line),
      ),
      child: Row(
        children: desktop
            ? [
                Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (var i = 0; i < 3; i++)
                      AnimatedContainer(
                        duration: DsDuration.normal,
                        width: 36,
                        height: 32,
                        decoration: BoxDecoration(
                          color: i == 0 ? accent.withValues(alpha: 0.9) : card,
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: DsSpace.md),
                Expanded(
                  child: AnimatedContainer(
                    duration: DsDuration.normal,
                    padding: const EdgeInsets.all(DsSpace.md),
                    decoration: BoxDecoration(
                      color: card,
                      borderRadius: DsRadius.controlR,
                      border: Border.all(color: text.withValues(alpha: 0.08)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(
                                Icons.dns_rounded,
                                size: 16,
                                color: accent,
                              ),
                            ),
                            const SizedBox(width: DsSpace.sm),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    l.textColorPreviewPrimary,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: text,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    l.textColorPreviewSecondary,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(color: soft, fontSize: 11),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                l.textColorPreviewMuted,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: muted, fontSize: 11),
                              ),
                            ),
                            AnimatedContainer(
                              duration: DsDuration.normal,
                              padding: const EdgeInsets.symmetric(
                                horizontal: DsSpace.md,
                                vertical: DsSpace.xs + 2,
                              ),
                              decoration: BoxDecoration(
                                color: accent,
                                borderRadius: DsRadius.pillR,
                              ),
                              child: Icon(
                                Icons.play_arrow_rounded,
                                size: 14,
                                color: _onColor(accent.withValues(alpha: 1)),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ]
            : [
                Expanded(
                  child: AnimatedContainer(
                    duration: DsDuration.normal,
                    padding: const EdgeInsets.all(DsSpace.md),
                    decoration: BoxDecoration(
                      color: card,
                      borderRadius: DsRadius.controlR,
                      border: Border.all(color: text.withValues(alpha: 0.08)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(
                                Icons.dns_rounded,
                                size: 16,
                                color: accent,
                              ),
                            ),
                            const SizedBox(width: DsSpace.sm),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    l.textColorPreviewPrimary,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: text,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    l.textColorPreviewSecondary,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(color: soft, fontSize: 11),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                l.textColorPreviewMuted,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: muted, fontSize: 11),
                              ),
                            ),
                            AnimatedContainer(
                              duration: DsDuration.normal,
                              padding: const EdgeInsets.symmetric(
                                horizontal: DsSpace.md,
                                vertical: DsSpace.xs + 2,
                              ),
                              decoration: BoxDecoration(
                                color: accent,
                                borderRadius: DsRadius.pillR,
                              ),
                              child: Icon(
                                Icons.play_arrow_rounded,
                                size: 14,
                                color: _onColor(accent.withValues(alpha: 1)),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: DsSpace.md),
                Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (var i = 0; i < 3; i++)
                      AnimatedContainer(
                        duration: DsDuration.normal,
                        width: 36,
                        height: 32,
                        decoration: BoxDecoration(
                          color: i == 0 ? accent.withValues(alpha: 0.9) : card,
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                  ],
                ),
              ],
      ),
    );
  }
}

class LandingCustomizeSheet extends StatefulWidget {
  final VoidCallback Function(AppFeature) callbackFor;
  final VoidCallback onClose;
  final bool desktop;
  const LandingCustomizeSheet({
    super.key,
    required this.callbackFor,
    required this.onClose,
    this.desktop = false,
  });

  @override
  State<LandingCustomizeSheet> createState() => LandingCustomizeSheetState();
}

class LandingCustomizeSheetState extends State<LandingCustomizeSheet> {
  AppFeature? _navOuter;
  AppFeature? _navFar;
  AppFeature? _navLeft;
  AppFeature? _navRight;
  late AccentPreset _accent;
  late BgPreset _bg;
  late double _opacity;
  late CardPreset _card;
  late double _cardOpacity;
  Color? _customAccent;
  Color? _customBg;
  Color? _customCard;
  Color? _customText;
  bool _saving = false;

  Color get _effectiveAccent => _customAccent ?? _accent.color;
  Color get _effectiveBg => _customBg ?? _bg.base;
  Color get _effectiveCard => _customCard ?? _card.color;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final svc = HomeCustomizationService.instance;
    final theme = ThemeService.instance;
    _navOuter = svc.navOuter;
    _navFar = svc.navFar;
    _navLeft = svc.navLeft;
    _navRight = svc.navRight;
    _accent = theme.accent;
    _bg = theme.bg;
    _opacity = theme.opacity;
    _card = theme.card;
    _cardOpacity = theme.cardOpacity;
    _customAccent = theme.customAccent;
    _customBg = theme.customBg;
    _customCard = theme.customCard;
    _customText = theme.customText;
  }

  String _hex(Color c) =>
      '#${c.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';

  void _openColorPicker({
    required Color current,
    required String title,
    required void Function(Color) onPick,
  }) {
    final l = AppLocalizations.of(context)!;
    Color tmp = current.withValues(alpha: 1);
    final hexController = TextEditingController(text: _hex(tmp));
    showDialog(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) {
          void applyHex(String v) {
            final hex = v.replaceAll('#', '').trim();
            final parsed = hex.length == 6
                ? int.tryParse('FF$hex', radix: 16)
                : null;
            if (parsed != null) setDlg(() => tmp = Color(parsed));
          }

          return Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: const EdgeInsets.all(DsSpace.gutter),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Container(
                padding: const EdgeInsets.all(DsSpace.gutter),
                decoration: BoxDecoration(
                  color: DsColor.surface,
                  borderRadius: DsRadius.cardR,
                  border: Border.all(color: DsColor.line),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(title, style: DsType.heading)),
                        DsIconButton(
                          icon: Icons.close_rounded,
                          size: 32,
                          tooltip: l.cancel,
                          onPressed: () => Navigator.of(ctx).pop(),
                        ),
                      ],
                    ),
                    const SizedBox(height: DsSpace.lg),
                    AnimatedContainer(
                      duration: DsDuration.fast,
                      height: 56,
                      decoration: BoxDecoration(
                        color: tmp,
                        borderRadius: DsRadius.controlR,
                        border: Border.all(color: DsColor.lineStrong),
                      ),
                    ),
                    const SizedBox(height: DsSpace.md),
                    SlidePicker(
                      pickerColor: tmp,
                      onColorChanged: (c) {
                        hexController.text = _hex(c);
                        setDlg(() => tmp = c);
                      },
                      colorModel: ColorModel.hsv,
                      enableAlpha: false,
                      showParams: false,
                      showIndicator: false,
                      sliderSize: const Size(double.infinity, 28),
                    ),
                    const SizedBox(height: DsSpace.sm),
                    DsField(
                      controller: hexController,
                      label: l.colorPickerHex,
                      icon: Icons.tag_rounded,
                      textInputAction: TextInputAction.done,
                      onChanged: applyHex,
                      onSubmitted: applyHex,
                    ),
                    const SizedBox(height: DsSpace.lg),
                    Row(
                      children: [
                        Expanded(
                          child: DsButton(
                            label: l.cancel,
                            tone: DsButtonTone.neutral,
                            expand: true,
                            onPressed: () => Navigator.of(ctx).pop(),
                          ),
                        ),
                        const SizedBox(width: DsSpace.sm),
                        Expanded(
                          child: DsButton(
                            label: l.colorPickerApply,
                            expand: true,
                            onPressed: () {
                              Navigator.of(ctx).pop();
                              onPick(tmp);
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ).whenComplete(hexController.dispose);
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final svc = HomeCustomizationService.instance;
    await Future.wait([
      svc.saveNavOuter(_navOuter),
      svc.saveNavFar(_navFar),
      svc.saveNavLeft(_navLeft),
      svc.saveNavRight(_navRight),
      svc.completeOnboarding(),
      ThemeService.instance.saveAll(),
    ]);
    if (!mounted) return;
    setState(() => _saving = false);
    widget.onClose();
  }

  Future<void> _reset() async {
    await HomeCustomizationService.instance.reset();
    await ThemeService.instance.reset();
    if (mounted) setState(_load);
  }

  Widget _navSection(AppLocalizations l) {
    final slots = [
      (l.outerSlot, _navOuter, (AppFeature? f) => _navOuter = f),
      (l.leftSlot, _navLeft, (AppFeature? f) => _navLeft = f),
      (l.rightSlot, _navRight, (AppFeature? f) => _navRight = f),
      (l.farSlot, _navFar, (AppFeature? f) => _navFar = f),
    ];
    return _Section(
      title: l.navigationSection,
      subtitle: l.navFixed,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < slots.length; i++) ...[
            if (i > 0)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: DsSpace.md),
                child: DsDivider(),
              ),
            LandingNavEditor(
              label: slots[i].$1,
              selected: slots[i].$2,
              onChanged: (f) => setState(() => slots[i].$3(f)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _textSection(AppLocalizations l) {
    final color = _customText ?? DsColor.text;
    return _Section(
      title: l.textColorSection,
      subtitle: l.textColorHint,
      trailing: _customText == null
          ? null
          : DsButton(
              label: l.resetLabel,
              tone: DsButtonTone.quiet,
              size: DsButtonSize.small,
              onPressed: () {
                setState(() => _customText = null);
                ThemeService.instance.setTextColorLive(null);
              },
            ),
      child: Row(
        children: [
          _SwatchDot(
            color: color,
            selected: _customText != null,
            tooltip: l.textColorPickerTitle,
            onTap: () => _openColorPicker(
              current: color,
              title: l.textColorPickerTitle,
              onPick: (c) {
                setState(() => _customText = c);
                ThemeService.instance.setTextColorLive(c);
              },
            ),
            child: Icon(
              Icons.colorize_rounded,
              size: 16,
              color: _onColor(color),
            ),
          ),
          const SizedBox(width: DsSpace.md),
          Expanded(
            child: Text(
              _hex(color),
              style: DsType.mono.copyWith(color: DsColor.textFaint),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final bgGradient = _customBg != null
        ? LinearGradient(colors: [_customBg!, _customBg!])
        : LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [_bg.tint.withValues(alpha: 0.85), _bg.base],
          );

    final sections = <Widget>[
      _LivePreview(
        desktop: widget.desktop,
        accent: _effectiveAccent.withValues(alpha: _opacity),
        background: bgGradient,
        card: _effectiveCard.withValues(alpha: _cardOpacity),
        text: _customText ?? DsColor.text,
      ),
      if (!widget.desktop) _navSection(l),
      LandingColorPickerSection(
        label: l.accentColorSection,
        currentColor: _effectiveAccent,
        customActive: _customAccent != null,
        presets: accentPresets
            .map(
              (p) => LandingColorSwatch(
                color: p.color,
                isSelected: _customAccent == null && p.id == _accent.id,
                onTap: () {
                  setState(() {
                    _accent = p;
                    _customAccent = null;
                  });
                  ThemeService.instance.setAccentLive(p);
                },
              ),
            )
            .toList(),
        onPickCustom: () => _openColorPicker(
          current: _effectiveAccent,
          title: l.accentColorSection,
          onPick: (c) {
            setState(() => _customAccent = c);
            ThemeService.instance.setCustomAccentLive(c);
          },
        ),
        footer: _OpacitySlider(
          label: l.opacityLabel,
          value: _opacity,
          min: 0.3,
          divisions: 14,
          color: _effectiveAccent,
          onChanged: (v) {
            setState(() => _opacity = v);
            ThemeService.instance.setOpacityLive(v);
          },
        ),
      ),
      LandingColorPickerSection(
        label: l.backgroundSection,
        currentColor: _effectiveBg,
        customActive: _customBg != null,
        presets: bgPresets
            .map(
              (p) => LandingColorSwatch(
                color: p.tint,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [p.tint.withValues(alpha: 0.85), p.base],
                ),
                isSelected: _customBg == null && p.id == _bg.id,
                onTap: () {
                  setState(() {
                    _bg = p;
                    _customBg = null;
                  });
                  ThemeService.instance.setBgLive(p);
                },
              ),
            )
            .toList(),
        onPickCustom: () => _openColorPicker(
          current: _effectiveBg,
          title: l.backgroundSection,
          onPick: (c) {
            setState(() => _customBg = c);
            ThemeService.instance.setCustomBgLive(c);
          },
        ),
      ),
      LandingColorPickerSection(
        label: l.cardsSection,
        currentColor: _effectiveCard,
        customActive: _customCard != null,
        presets: cardPresets
            .map(
              (p) => LandingColorSwatch(
                color: p.color,
                isSelected: _customCard == null && p.id == _card.id,
                onTap: () {
                  setState(() {
                    _card = p;
                    _customCard = null;
                  });
                  ThemeService.instance.setCardLive(p);
                },
              ),
            )
            .toList(),
        onPickCustom: () => _openColorPicker(
          current: _effectiveCard,
          title: l.cardsSection,
          onPick: (c) {
            setState(() => _customCard = c);
            ThemeService.instance.setCustomCardLive(c);
          },
        ),
        footer: _OpacitySlider(
          label: l.opacityLabel,
          value: _cardOpacity,
          min: 0.1,
          divisions: 18,
          color: _effectiveAccent,
          onChanged: (v) {
            setState(() => _cardOpacity = v);
            ThemeService.instance.setCardOpacityLive(v);
          },
        ),
      ),
      _textSection(l),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DsHeader(
          title: l.customizeLabel,
          subtitle: widget.desktop
              ? l.customizeSubtitleDesktop
              : l.customizeSubtitle,
          leading: widget.desktop
              ? null
              : DsIconButton(
                  icon: Icons.arrow_back_rounded,
                  size: 36,
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  onPressed: widget.onClose,
                ),
          actions: [
            DsButton(
              label: l.resetLabel,
              tone: DsButtonTone.quiet,
              size: DsButtonSize.small,
              onPressed: _saving ? null : _reset,
            ),
            DsButton(
              label: l.save,
              size: DsButtonSize.small,
              busy: _saving,
              onPressed: _save,
            ),
          ],
        ),
        if (widget.desktop)
          Expanded(child: _desktopBody(sections))
        else
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                DsSpace.gutter,
                0,
                DsSpace.gutter,
                DsSpace.xxxl + BarInset.of(context),
              ),
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: double.infinity),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < sections.length; i++) ...[
                        if (i > 0) const SizedBox(height: DsSpace.md),
                        sections[i],
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _desktopBody(List<Widget> sections) {
    final preview = sections.first;
    final rest = sections.skip(1).toList();
    return LayoutBuilder(
      builder: (context, box) {
        final split = box.maxWidth >= 900;
        final grid = LayoutBuilder(
          builder: (context, inner) {
            final columns = inner.maxWidth >= 640 ? 2 : 1;
            final itemWidth =
                (inner.maxWidth - DsSpace.lg * (columns - 1)) / columns;
            return Wrap(
              spacing: DsSpace.lg,
              runSpacing: DsSpace.lg,
              children: [
                for (final section in rest)
                  SizedBox(width: itemWidth, child: section),
              ],
            );
          },
        );
        if (!split) {
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              DsSpace.xl,
              0,
              DsSpace.xl,
              DsSpace.xxxl,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                preview,
                const SizedBox(height: DsSpace.lg),
                grid,
              ],
            ),
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 340,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  DsSpace.xl,
                  0,
                  DsSpace.lg,
                  DsSpace.xl,
                ),
                child: preview,
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  DsSpace.sm,
                  0,
                  DsSpace.xl,
                  DsSpace.xxxl,
                ),
                child: Align(
                  alignment: Alignment.topLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1100),
                    child: grid,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
