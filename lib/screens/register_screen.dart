import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/services.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import '../design/design.dart';
import '../services/auth_service.dart';
import '../services/user_service.dart';
import '../services/push_notification_service.dart';

class RegisterScreen extends StatefulWidget {
  final VoidCallback onRegistered;
  const RegisterScreen({super.key, required this.onRegistered});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _usernameCtrl = TextEditingController();
  final _displayNameCtrl = TextEditingController();
  bool _loading = false;
  bool _acceptedTerms = false;
  String? _error;
  Timer? _checkTimer;
  int _checkSeq = 0;
  String? _checkedName;
  bool? _available;
  String? _unavailableReason;

  @override
  void initState() {
    super.initState();
    final user = AuthService.currentUser;
    final suggestion = UserService.suggestUsername(
      displayName: user?.displayName,
      email: user?.email,
    );
    if (suggestion.isNotEmpty) {
      _usernameCtrl.text = suggestion;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scheduleCheck(suggestion, immediate: true);
      });
    }
    final name = user?.displayName?.trim();
    if (name != null && name.isNotEmpty && name.length <= 32) {
      _displayNameCtrl.text = name;
    }
  }

  void _scheduleCheck(String value, {bool immediate = false}) {
    _checkTimer?.cancel();
    final username = value.trim();
    _checkSeq++;
    setState(() {
      _checkedName = null;
      _available = null;
      _unavailableReason = null;
    });
    if (!RegExp(r'^[a-z0-9_]{3,20}$').hasMatch(username)) return;
    final seq = _checkSeq;
    _checkTimer = Timer(
      immediate ? Duration.zero : const Duration(milliseconds: 450),
      () async {
        final result = await UserService.checkUsername(username);
        if (!mounted || seq != _checkSeq || result.available == null) return;
        final replacement = result.suggestion;
        if (immediate && result.available == false && replacement != null) {
          _usernameCtrl.text = replacement;
          setState(() {
            _checkedName = replacement;
            _available = true;
            _unavailableReason = null;
          });
          return;
        }
        setState(() {
          _checkedName = username;
          _available = result.available;
          _unavailableReason = result.reason;
        });
      },
    );
  }

  String? _usernameStatus(AppLocalizations l) {
    if (_checkedName != _usernameCtrl.text.trim() || _available == null) {
      return null;
    }
    if (_available!) return l.usernameAvailable;
    return switch (_unavailableReason) {
      'reserved' => l.usernameReserved,
      'format' => l.usernameFormatError,
      _ => l.usernameTaken,
    };
  }

  @override
  void dispose() {
    _checkTimer?.cancel();
    _usernameCtrl.dispose();
    _displayNameCtrl.dispose();
    super.dispose();
  }

  Future<void> _openPage(String path) async {
    final uri = Uri.parse('https://mccompanion.net/$path');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _register() async {
    final username = _usernameCtrl.text.trim();
    final l = AppLocalizations.of(context)!;
    if (username.isEmpty) {
      setState(() => _error = l.usernameRequired);
      return;
    }
    if (!RegExp(r'^[a-z0-9_]{3,20}$').hasMatch(username)) {
      setState(() => _error = l.usernameFormatError);
      return;
    }
    if (!_acceptedTerms) {
      setState(() => _error = l.termsRequired);
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    final result = await UserService.register(
      acceptedTerms: _acceptedTerms,
      username: username,
      displayName: _displayNameCtrl.text.trim(),
    );

    if (!mounted) return;

    if (result.user != null) {
      await PushNotificationService.onUserSignedIn();
      unawaited(UserService.sendVerificationEmail());
      if (!mounted) return;
      widget.onRegistered();
      return;
    }

    setState(() {
      _loading = false;
      final l = AppLocalizations.of(context)!;
      _error = switch (result.error) {
        'username_taken' => l.usernameTaken,
        'username_reserved' => l.usernameReserved,
        'terms_not_accepted' => l.termsRequired,
        'network_error' => l.noConnectionError,
        _ => result.message ?? l.somethingWentWrong,
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 40),
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: AppTheme.accent.withValues(alpha: 0.12),
                      borderRadius: DsRadius.cardR,
                      border: Border.all(
                        color: AppTheme.accent.withValues(alpha: 0.30),
                      ),
                    ),
                    child: Icon(
                      Icons.person_add_rounded,
                      color: AppTheme.accent,
                      size: 28,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    AppLocalizations.of(context)!.createProfile,
                    style: TextStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    AppLocalizations.of(context)!.chooseUniqueUsername,
                    style: TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 13,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 32),
                  _label(AppLocalizations.of(context)!.usernameFieldLabel),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _usernameCtrl,
                    autocorrect: false,
                    textInputAction: TextInputAction.next,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(
                        RegExp(r'[a-zA-Z0-9_]'),
                      ),
                      TextInputFormatter.withFunction(
                        (oldValue, newValue) => newValue.copyWith(
                          text: newValue.text.toLowerCase(),
                        ),
                      ),
                    ],
                    style: TextStyle(color: AppTheme.textPrimary),
                    decoration: InputDecoration(
                      hintText: AppLocalizations.of(context)!
                          .usernameExampleHint,
                      prefixIcon: Icon(
                        Icons.alternate_email_rounded,
                        size: 18,
                        color: AppTheme.textMuted,
                      ),
                    ),
                    onChanged: (value) {
                      if (_error != null) setState(() => _error = null);
                      _scheduleCheck(value);
                    },
                  ),
                  const SizedBox(height: 6),
                  Builder(
                    builder: (context) {
                      final l = AppLocalizations.of(context)!;
                      final status = _usernameStatus(l);
                      return Text(
                        status ?? l.usernameFormatHint,
                        style: TextStyle(
                          color: status == null
                              ? AppTheme.textMuted
                              : (_available == true
                                    ? AppTheme.success
                                    : AppTheme.error),
                          fontSize: 11,
                          fontWeight: status == null
                              ? FontWeight.normal
                              : FontWeight.w600,
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 20),
                  _label(AppLocalizations.of(context)!.displayNameOptional),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _displayNameCtrl,
                    textInputAction: TextInputAction.done,
                    style: TextStyle(color: AppTheme.textPrimary),
                    decoration: InputDecoration(
                      hintText: AppLocalizations.of(context)!
                          .displayNameExampleHint,
                      prefixIcon: Icon(
                        Icons.badge_rounded,
                        size: 18,
                        color: AppTheme.textMuted,
                      ),
                    ),
                    onSubmitted: (_) => _register(),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.error.withValues(alpha: 0.08),
                        borderRadius: DsRadius.controlR,
                        border: Border.all(
                          color: AppTheme.error.withValues(alpha: 0.30),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.error_outline_rounded,
                            color: AppTheme.error,
                            size: 16,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _error!,
                              style: const TextStyle(
                                color: AppTheme.error,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Checkbox(
                        value: _acceptedTerms,
                        onChanged: (v) => setState(() {
                          _acceptedTerms = v ?? false;
                          if (_acceptedTerms &&
                              _error ==
                                  AppLocalizations.of(context)!.termsRequired) {
                            _error = null;
                          }
                        }),
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: _TermsSentence(onOpen: _openPage),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  DsButton(
                    label: AppLocalizations.of(context)!.createProfile,
                    size: DsButtonSize.large,
                    expand: true,
                    busy: _loading,
                    onPressed: _register,
                  ),
                  const SizedBox(height: 40),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _label(String text) => Text(
    text,
    style: TextStyle(
      color: AppTheme.textSecondary,
      fontSize: 12,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.4,
    ),
  );
}

class _TermsSentence extends StatelessWidget {
  const _TermsSentence({required this.onOpen});

  final void Function(String path) onOpen;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final terms = l.termsOfService;
    final privacy = l.privacyPolicy;
    final sentence = l.termsAgreement(terms, privacy);

    final base = TextStyle(fontSize: 13, color: AppTheme.textSecondary);
    final link = base.copyWith(
      color: AppTheme.accent,
      decoration: TextDecoration.underline,
    );

    final spans = <InlineSpan>[];
    var rest = sentence;
    while (rest.isNotEmpty) {
      final iTerms = rest.indexOf(terms);
      final iPrivacy = rest.indexOf(privacy);
      final candidates = [
        if (iTerms >= 0) (iTerms, terms, 'terms'),
        if (iPrivacy >= 0) (iPrivacy, privacy, 'privacy'),
      ]..sort((a, b) => a.$1.compareTo(b.$1));

      if (candidates.isEmpty) {
        spans.add(TextSpan(text: rest, style: base));
        break;
      }

      final (index, label, path) = candidates.first;
      if (index > 0) {
        spans.add(TextSpan(text: rest.substring(0, index), style: base));
      }
      spans.add(
        TextSpan(
          text: label,
          style: link,
          recognizer: TapGestureRecognizer()..onTap = () => onOpen(path),
        ),
      );
      rest = rest.substring(index + label.length);
    }

    return Text.rich(TextSpan(children: spans));
  }
}
