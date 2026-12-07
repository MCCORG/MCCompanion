import 'package:material_ui/material_ui.dart';

import '../../design/design.dart';
import '../../l10n/app_localizations.dart';
import '../../services/auth_service.dart';
import '../../services/user_service.dart';
import '../../theme/app_theme.dart';
import '../components/app_toast.dart';

class AddFriendButton extends StatefulWidget {
  final String username;
  final String initialStatus;
  final DsButtonSize size;
  final ValueChanged<String>? onStatusChanged;

  const AddFriendButton({
    super.key,
    required this.username,
    this.initialStatus = 'none',
    this.size = DsButtonSize.small,
    this.onStatusChanged,
  });

  @override
  State<AddFriendButton> createState() => _AddFriendButtonState();
}

class _AddFriendButtonState extends State<AddFriendButton> {
  late String _status = widget.initialStatus;
  bool _busy = false;

  @override
  void didUpdateWidget(AddFriendButton old) {
    super.didUpdateWidget(old);
    if (old.username != widget.username ||
        old.initialStatus != widget.initialStatus) {
      _status = widget.initialStatus;
    }
  }

  void _setStatus(String status) {
    setState(() => _status = status);
    widget.onStatusChanged?.call(status);
  }

  Future<void> _send() async {
    setState(() => _busy = true);
    final error = await UserService.sendFriendRequest(widget.username);
    if (!mounted) return;
    setState(() => _busy = false);
    final l = AppLocalizations.of(context)!;
    switch (error) {
      case null:
        _setStatus('pending_sent');
        AppToast.show(
          context,
          message: l.friendRequestSent,
          icon: Icons.check_circle_rounded,
          color: AppTheme.success,
        );
      case UserService.nowFriends:
        _setStatus('friends');
        AppToast.show(
          context,
          message: l.nowFriendsWith(widget.username),
          icon: Icons.check_circle_rounded,
          color: AppTheme.success,
        );
      case 'already_friends':
        _setStatus('friends');
      case 'request_pending':
        _setStatus('pending_sent');
      default:
        AppToast.show(
          context,
          message: switch (error) {
            'not_found' => l.userNotFoundMsg2,
            'blocked' => l.cannotSendRequestMsg,
            _ => l.somethingWentWrong,
          },
          icon: Icons.error_outline_rounded,
          color: AppTheme.error,
        );
    }
  }

  Future<void> _accept() async {
    setState(() => _busy = true);
    final ok = await UserService.acceptFriendRequest(widget.username);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return;
    _setStatus('friends');
    AppToast.show(
      context,
      message: AppLocalizations.of(context)!.nowFriendsWith(widget.username),
      icon: Icons.check_circle_rounded,
      color: AppTheme.success,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (AuthService.currentUser == null ||
        _status == 'self' ||
        UserService.knownUsername == widget.username) {
      return const SizedBox.shrink();
    }
    final l = AppLocalizations.of(context)!;
    return switch (_status) {
      'friends' => DsButton(
        label: l.friendsStateLabel,
        icon: Icons.check_rounded,
        tone: DsButtonTone.neutral,
        size: widget.size,
        onPressed: null,
      ),
      'pending_sent' => DsButton(
        label: l.requestSentButton,
        icon: Icons.schedule_rounded,
        tone: DsButtonTone.neutral,
        size: widget.size,
        onPressed: null,
      ),
      'pending_received' => DsButton(
        label: l.acceptRequestButton,
        icon: Icons.check_rounded,
        size: widget.size,
        busy: _busy,
        onPressed: _accept,
      ),
      _ => DsButton(
        label: l.addFriendButton,
        icon: Icons.person_add_alt_1_rounded,
        size: widget.size,
        busy: _busy,
        onPressed: _send,
      ),
    };
  }
}
