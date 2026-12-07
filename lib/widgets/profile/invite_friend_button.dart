import '../../util/share_text.dart';
import 'package:material_ui/material_ui.dart';

import '../../design/design.dart';
import '../../l10n/app_localizations.dart';
import '../../services/user_service.dart';
import '../../theme/app_theme.dart';
import '../components/app_toast.dart';

class InviteFriendButton extends StatefulWidget {
  final bool expand;
  final DsButtonTone tone;

  const InviteFriendButton({
    super.key,
    this.expand = false,
    this.tone = DsButtonTone.accent,
  });

  @override
  State<InviteFriendButton> createState() => _InviteFriendButtonState();
}

class _InviteFriendButtonState extends State<InviteFriendButton> {
  bool _busy = false;

  Future<void> _invite() async {
    setState(() => _busy = true);
    final url = await UserService.getFriendInviteUrl();
    if (!mounted) return;
    setState(() => _busy = false);
    final l = AppLocalizations.of(context)!;
    if (url == null) {
      AppToast.show(
        context,
        message: l.inviteUnavailable,
        icon: Icons.error_outline_rounded,
        color: AppTheme.error,
      );
      return;
    }
    await shareText(context, l.inviteShareText(url));
  }

  @override
  Widget build(BuildContext context) {
    return DsButton(
      label: AppLocalizations.of(context)!.inviteFriend,
      icon: Icons.ios_share_rounded,
      tone: widget.tone,
      size: DsButtonSize.small,
      expand: widget.expand,
      busy: _busy,
      onPressed: _invite,
    );
  }
}
