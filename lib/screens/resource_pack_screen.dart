import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;

import '../constants/app_constants.dart';
import 'rp_merger_screen.dart';
import '../l10n/app_localizations.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../design/design.dart';
import '../layout/bar_width.dart';
import '../layout/bar_inset.dart';
import '../layout/platform.dart';
import '../util/pack_file_picker.dart';
import '../util/resource_pack_prefs.dart';
import '../widgets/components/app_toast.dart';
import '../widgets/components/swipe_back.dart';
import '../widgets/resource_pack/rp_active_pack_banner.dart';
import '../widgets/resource_pack/rp_info_section.dart';
import '../widgets/resource_pack/rp_tab_bar.dart';
import '../widgets/resource_pack/rp_tab_info_box.dart';
import '../theme/app_tokens.dart';

class ResourcePackScreen extends StatefulWidget {
  final VoidCallback onBack;
  final VoidCallback? onNeedsRegistration;
  const ResourcePackScreen({
    super.key,
    required this.onBack,
    this.onNeedsRegistration,
  });

  @override
  State<ResourcePackScreen> createState() => _ResourcePackScreenState();
}

const _uploadTimeout = Duration(minutes: 3);

bool _isNotRegistered(int status, String body) {
  if (status != 403) return false;
  try {
    return (jsonDecode(body) as Map<String, dynamic>)['error'] ==
        'not_registered';
  } catch (_) {
    return false;
  }
}

class _ResourcePackScreenState extends State<ResourcePackScreen> {
  bool _enabled = false;
  bool _loaded = false;
  RpInputMode _mode = RpInputMode.upload;

  String? _uploadedFilename;
  String? _uploadedUrl;
  bool _uploading = false;
  bool _isDragging = false;

  bool _hasPack = false;
  String? _activePackName;

  @override
  void initState() {
    super.initState();
    _load();
    ResourcePackPrefs.revision.addListener(_load);
  }

  Future<void> _load() async {
    final url = await ResourcePackPrefs.getUrl();
    final enabled = await ResourcePackPrefs.isEnabled();
    final filename = await ResourcePackPrefs.getFilename();
    final isUpload = await ResourcePackPrefs.isUpload();
    if (!mounted) return;
    final hasPack = url != null && url.isNotEmpty;
    setState(() {
      _enabled = enabled;
      _uploadedFilename = filename;
      _uploadedUrl = (isUpload && url != null && url.isNotEmpty) ? url : null;
      _hasPack = hasPack;
      _activePackName = filename;
      _loaded = true;
    });
  }

  Future<void> _pickAndUpload() async {
    if (_uploading) return;
    setState(() => _uploading = true);
    try {
      final (:files, :rejected) = await pickPackFiles();
      if (!mounted) return;
      if (files.isEmpty) {
        setState(() => _uploading = false);
        if (rejected) {
          AppToast.show(
            context,
            message: AppLocalizations.of(context)!.rpWrongFileType,
            icon: Icons.error_outline_rounded,
            color: AppTheme.error,
          );
        }
        return;
      }
      final file = files.first;
      final (:bytes, :tooLarge) = await readPackBytesBounded(file);
      if (!mounted) return;
      if (tooLarge) {
        _rejectPack(PackFormat.tooLarge);
        return;
      }
      if (bytes == null) {
        setState(() => _uploading = false);
        return;
      }
      await _validateAndUpload(bytes, file.name);
    } catch (e) {
      if (mounted) setState(() => _uploading = false);
    }
  }

  void _rejectPack(PackFormat format) {
    setState(() => _uploading = false);
    final l = AppLocalizations.of(context)!;
    AppToast.show(
      context,
      message: format == PackFormat.tooLarge
          ? l.rpPackTooLarge
          : l.rpInvalidPackFormat,
      icon: Icons.error_outline_rounded,
      color: AppTheme.error,
    );
  }

  Future<void> _validateAndUpload(Uint8List bytes, String name) async {
    final inspection = inspectPackBytes(bytes);
    if (!mounted) return;
    if (inspection.format != PackFormat.bedrock) {
      _rejectPack(inspection.format);
      return;
    }
    if (inspection.hasBehaviorContent) {
      AppToast.show(
        context,
        message: AppLocalizations.of(context)!.rpBehaviorContentWarning,
        icon: Icons.warning_amber_rounded,
        color: AppTheme.warning,
      );
    }
    await _uploadBytes(bytes, name);
  }

  Future<void> _uploadBytes(Uint8List bytes, String name) async {
    setState(() => _uploading = true);
    try {
      final token = await AuthService.getIdToken();
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('${AppConstants.apiBase}/api/resource-pack/upload'),
      );
      if (token != null) request.headers['Authorization'] = 'Bearer $token';
      request.files.add(
        http.MultipartFile.fromBytes('pack', bytes, filename: name),
      );

      final streamed = await request.send().timeout(_uploadTimeout);
      final body = await streamed.stream.bytesToString().timeout(
        _uploadTimeout,
      );

      if (streamed.statusCode == 200) {
        final data = jsonDecode(body) as Map<String, dynamic>;
        final url = data['url'] as String;
        await ResourcePackPrefs.save(
          url: url,
          enabled: _enabled,
          filename: name,
          isUpload: true,
        );
        if (!mounted) return;
        setState(() {
          _uploadedUrl = url;
          _uploadedFilename = name;
          _hasPack = true;
          _activePackName = name;
          _uploading = false;
        });
        AppToast.show(
          context,
          message: AppLocalizations.of(context)!.rpToastSaved,
          icon: Icons.check_rounded,
          color: AppTheme.accent,
        );
        final l = AppLocalizations.of(context)!;
        _showDialog(
          context,
          l.rpClearMinecraftTitle,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l.rpClearWhy,
                style: TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 13,
                  height: 1.6,
                ),
              ),
              const SizedBox(height: 16),
              RpModalStep(n: '1', text: l.rpClearStep1),
              RpModalStep(n: '2', text: l.rpClearStep2),
              RpModalStep(n: '3', text: l.rpClearStep3),
            ],
          ),
          icon: Icons.cleaning_services_rounded,
          iconColor: AppTheme.info,
        );
      } else if (_isNotRegistered(streamed.statusCode, body)) {
        if (!mounted) return;
        setState(() => _uploading = false);
        AppToast.show(
          context,
          message: AppLocalizations.of(context)!.rpRegisterFirst,
          icon: Icons.person_add_alt_1_rounded,
          color: AppTheme.warning,
        );
        widget.onNeedsRegistration?.call();
      } else {
        if (!mounted) return;
        setState(() => _uploading = false);
        AppToast.show(
          context,
          message: AppLocalizations.of(
            context,
          )!.rpUploadFailedCode(streamed.statusCode),
          icon: Icons.error_outline_rounded,
          color: AppTheme.error,
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _uploading = false);
      AppToast.show(
        context,
        message: AppLocalizations.of(context)!.rpUploadFailed(e.toString()),
        icon: Icons.error_outline_rounded,
        color: AppTheme.error,
      );
    }
  }

  Future<void> _deleteUpload() async {
    await ResourcePackPrefs.clear();
    if (!mounted) return;
    setState(() {
      _uploadedFilename = null;
      _uploadedUrl = null;
      _enabled = false;
      _hasPack = false;
      _activePackName = null;
    });
  }

  Future<void> _toggleEnabled(bool v) async {
    setState(() => _enabled = v);
    await ResourcePackPrefs.setEnabled(v);
  }

  Future<void> _uploadFromPath(String path, String name) async {
    if (_uploading) return;
    setState(() => _uploading = true);
    try {
      final file = File(path);
      if (await file.length() > maxPackFileBytes) {
        if (mounted) _rejectPack(PackFormat.tooLarge);
        return;
      }
      await _validateAndUpload(await file.readAsBytes(), name);
    } catch (_) {
      if (mounted) setState(() => _uploading = false);
    }
  }

  void _showDialog(
    BuildContext context,
    String title,
    Widget body, {
    IconData icon = Icons.info_rounded,
    Color iconColor = DsColor.info,
  }) {
    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.65),
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(20, 20, 12, 16),
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.08),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(16),
                  ),
                  border: Border(
                    bottom: BorderSide(
                      color: iconColor.withValues(alpha: 0.18),
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: iconColor.withValues(alpha: 0.15),
                        borderRadius: AppRadius.small,
                      ),
                      child: Icon(icon, color: iconColor, size: 18),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        title,
                        style: TextStyle(
                          color: AppTheme.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: Icon(
                        Icons.close_rounded,
                        color: AppTheme.textMuted,
                        size: 18,
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                    ),
                  ],
                ),
              ),
              SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
                child: body,
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    ResourcePackPrefs.revision.removeListener(_load);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final showControls = _mode == RpInputMode.upload;

    return SwipeBack(
      onBack: widget.onBack,
      child: Column(
        children: [
          DsHeader(
            title: l.rpScreenTitle,
            leading: useClientLayout(context)
                ? null
                : DsIconButton(
                    icon: Icons.arrow_back_rounded,
                    size: 36,
                    onPressed: widget.onBack,
                  ),
          ),

          Expanded(
            child: !_loaded
                ? Center(
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.8,
                        color: DsColor.textFaint,
                      ),
                    ),
                  )
                : LayoutBuilder(
                    builder: (context, constraints) =>
                        useClientLayout(context) &&
                            constraints.maxWidth >= _desktopSplitWidth
                        ? _buildDesktop(l, showControls)
                        : _buildSingleColumn(l, showControls),
                  ),
          ),
        ],
      ),
    );
  }

  static const double _desktopSplitWidth = 900;
  static const double _filterColumnWidth = 320;
  static const double _paneContentWidth = 720;
  static const double _mergerWidth = 900;

  Widget _buildSingleColumn(AppLocalizations l, bool showControls) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: DsSpace.gutter),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: useClientLayout(context) ? kDesktopPageWidth : 720,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 20),

              _buildActiveBanner(),
              const SizedBox(height: 16),

              BarWidth(
                maxWidth: 560,
                child: RpTabBar(
                  mode: _mode,
                  onSelect: (m) => setState(() => _mode = m),
                ),
              ),
              const SizedBox(height: 16),

              if (_mode == RpInputMode.upload) _buildUploadSection(l),
              if (_mode == RpInputMode.merge) ...[
                RpTabInfoBox(text: l.rpTabMergeInfo),
                const SizedBox(height: 16),
              ],
              _buildMerger(),

              if (showControls) ...[
                const SizedBox(height: 28),
                RpInfoSection(showDialog: _showDialog),
              ],

              SizedBox(height: 32 + BarInset.of(context)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActiveBanner() {
    return RpActivePackBanner(
      name: _hasPack ? _activePackName : null,
      enabled: _enabled,
      onToggle: _hasPack ? _toggleEnabled : null,
      onRemove: _hasPack ? _deleteUpload : null,
    );
  }

  Widget _buildMerger() {
    return Offstage(
      offstage: _mode != RpInputMode.merge,
      child: RpMergerWidget(
        key: const ValueKey('merger'),
        onNeedsRegistration: widget.onNeedsRegistration,
        onActivated: (url, filename) {
          setState(() {
            _uploadedUrl = url;
            _uploadedFilename = filename;
            _hasPack = true;
            _activePackName = filename;
            _mode = RpInputMode.upload;
          });
          AppToast.show(
            context,
            message: AppLocalizations.of(context)!.rpMergerSetActiveToast,
            icon: Icons.check_rounded,
            color: AppTheme.accent,
          );
        },
      ),
    );
  }

  String _tabInfo(AppLocalizations l) => switch (_mode) {
    RpInputMode.upload => l.rpTabUploadInfo,
    RpInputMode.merge => l.rpTabMergeInfo,
  };

  Widget _buildDesktop(AppLocalizations l, bool showControls) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: _filterColumnWidth,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              DsSpace.gutter,
              20,
              DsSpace.lg,
              DsSpace.xxxl,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildActiveBanner(),
                const SizedBox(height: DsSpace.lg),
                _buildDesktopTabs(l),
                const SizedBox(height: DsSpace.sm),
                RpTabInfoBox(text: _tabInfo(l)),
              ],
            ),
          ),
        ),
        Container(width: 1, color: DsColor.line),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              DsSpace.lg,
              20,
              DsSpace.gutter,
              32,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_mode == RpInputMode.upload)
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: _paneContentWidth,
                      ),
                      child: _buildUploadSection(l, showInfo: false),
                    ),
                  ),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: _mergerWidth),
                    child: _buildMerger(),
                  ),
                ),
                if (showControls) ...[
                  const SizedBox(height: 28),
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: _paneContentWidth,
                      ),
                      child: RpInfoSection(showDialog: _showDialog),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDesktopTabs(AppLocalizations l) {
    Widget tab(RpInputMode mode, String label, IconData icon) => Padding(
      padding: const EdgeInsets.only(bottom: DsSpace.sm),
      child: DsButton(
        label: label,
        icon: icon,
        expand: true,
        tone: _mode == mode ? DsButtonTone.accent : DsButtonTone.quiet,
        onPressed: () => setState(() => _mode = mode),
      ),
    );

    return Column(
      children: [
        tab(RpInputMode.upload, l.rpUploadTab, Icons.upload_rounded),
        tab(RpInputMode.merge, l.rpMergerTitle, Icons.merge_rounded),
      ],
    );
  }

  Widget _buildUploadSection(AppLocalizations l, {bool showInfo = true}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showInfo) ...[
          RpTabInfoBox(text: l.rpTabUploadInfo),
          const SizedBox(height: 16),
        ],
        if (_uploading)
          _buildUploadButton(l)
        else if (_uploadedUrl != null && _uploadedFilename != null)
          _buildReplaceHint(l)
        else
          _buildUploadButton(l),
      ],
    );
  }

  Widget _buildReplaceHint(AppLocalizations l) {
    return DsButton(
      label: _uploading ? l.rpUploading : l.rpReplaceFile,
      icon: Icons.swap_horiz_rounded,
      tone: DsButtonTone.neutral,
      expand: true,
      busy: _uploading,
      onPressed: _uploading ? null : _pickAndUpload,
    );
  }

  Widget _buildUploadButton(AppLocalizations l) {
    final active = _isDragging && !_uploading;
    final highlighted = active || _uploading;
    return DropTarget(
      onDragEntered: (_) => setState(() => _isDragging = true),
      onDragExited: (_) => setState(() => _isDragging = false),
      onDragDone: (detail) {
        setState(() => _isDragging = false);
        if (_uploading) return;
        final file = detail.files.firstWhere(
          (f) => f.name.endsWith('.zip') || f.name.endsWith('.mcpack'),
          orElse: () => detail.files.first,
        );
        if (!file.name.endsWith('.zip') && !file.name.endsWith('.mcpack')) {
          return;
        }
        _uploadFromPath(file.path, file.name);
      },
      child: GestureDetector(
        onTap: _uploading ? null : _pickAndUpload,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: DsDuration.fast,
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: DsSpace.xxl),
          decoration: BoxDecoration(
            color: active
                ? DsColor.accent.withValues(alpha: 0.08)
                : DsColor.surface,
            borderRadius: DsRadius.cardR,
            border: Border.all(
              color: highlighted
                  ? DsColor.accent.withValues(alpha: 0.6)
                  : DsColor.line,
              width: highlighted ? 1.5 : 1,
            ),
          ),
          child: _uploading
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 28,
                      height: 28,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: DsColor.accent,
                      ),
                    ),
                    const SizedBox(height: DsSpace.md),
                    Text(l.rpUploading, style: DsType.label),
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      active
                          ? Icons.file_download_rounded
                          : Icons.upload_file_rounded,
                      color: active ? DsColor.accent : DsColor.textFaint,
                      size: 32,
                    ),
                    const SizedBox(height: DsSpace.md),
                    Text(
                      active ? l.rpDropToUpload : l.rpUploadButton,
                      style: DsType.bodyStrong.copyWith(
                        color: active ? DsColor.accent : DsColor.text,
                      ),
                    ),
                    const SizedBox(height: DsSpace.xs),
                    Text(l.rpUploadHint, style: DsType.caption),
                  ],
                ),
        ),
      ),
    );
  }
}
