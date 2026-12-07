import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../design/design.dart';
import '../../l10n/app_localizations.dart';
import '../../models/user_model.dart';
import '../../services/auth_service.dart';
import '../../services/presence_service.dart';
import '../../services/user_service.dart';

class FriendsPlayingStrip extends StatefulWidget {
  final TextEditingController ipController;
  final TextEditingController portController;

  const FriendsPlayingStrip({
    super.key,
    required this.ipController,
    required this.portController,
  });

  @override
  State<FriendsPlayingStrip> createState() => _FriendsPlayingStripState();
}

class _FriendsPlayingStripState extends State<FriendsPlayingStrip> {
  List<FriendModel> _playing = const [];
  StreamSubscription<({String uid, bool online})>? _presenceSub;
  Timer? _reload;

  @override
  void initState() {
    super.initState();
    _load();
    _presenceSub = PresenceService.presenceStream.listen((_) {
      _reload?.cancel();
      _reload = Timer(const Duration(seconds: 2), _load);
    });
  }

  @override
  void dispose() {
    _presenceSub?.cancel();
    _reload?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    if (AuthService.currentUser == null) return;
    final friends = await UserService.getFriends();
    if (!mounted) return;
    setState(() {
      _playing = friends.where((f) => f.online && f.session != null).toList();
    });
  }

  void _join(FriendSession session) {
    widget.ipController.text = session.serverIp;
    widget.portController.text = session.serverPort.toString();
  }

  @override
  Widget build(BuildContext context) {
    if (_playing.isEmpty) return const SizedBox.shrink();
    final l = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        DsSpace.gutter,
        DsSpace.md,
        DsSpace.gutter,
        0,
      ),
      child: DsCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l.friendsPlayingNow,
              style: TextStyle(
                color: DsColor.textFaint,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: DsSpace.sm),
            for (final friend in _playing)
              Padding(
                padding: const EdgeInsets.only(top: DsSpace.xs),
                child: Row(
                  children: [
                    Icon(
                      Icons.sports_esports_rounded,
                      size: 16,
                      color: DsColor.accent,
                    ),
                    const SizedBox(width: DsSpace.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            friend.displayLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: DsColor.text,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            friend.session!.serverIp,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: DsColor.textFaint,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: DsSpace.sm),
                    DsButton(
                      label: l.joinFriendServer,
                      size: DsButtonSize.small,
                      onPressed: () => _join(friend.session!),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
