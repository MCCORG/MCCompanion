import 'invite_friend_button.dart';
import 'package:material_ui/material_ui.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../../design/design.dart';
import '../../models/user_model.dart';
import '../../services/user_service.dart';
import '../../widgets/components/app_toast.dart';
import 'profile_common.dart';
import 'profile_header.dart';
import 'profile_cards.dart';
import 'profile_friend_tiles.dart';
import '../../layout/bar_inset.dart';

class ProfileTab extends StatefulWidget {
  final UserModel? me;
  final Future<void> Function() onRefresh;
  final Future<void> Function() onSignOut;
  final Future<void> Function() onDeleteAccount;
  const ProfileTab({
    super.key,
    required this.me,
    required this.onRefresh,
    required this.onSignOut,
    required this.onDeleteAccount,
  });

  @override
  State<ProfileTab> createState() => ProfileTabState();
}

class ProfileTabState extends State<ProfileTab> {
  bool? _appearOffline;
  bool? _shareServer;

  bool get _effectiveAppearOffline =>
      _appearOffline ?? widget.me?.appearOffline ?? false;

  bool get _effectiveShareServer =>
      _shareServer ?? widget.me?.shareServer ?? false;

  Future<void> _toggleShareServer(bool value) async {
    setState(() => _shareServer = value);
    final updated = await UserService.updateMe(shareServer: value);
    if (!mounted) return;
    if (updated == null) {
      setState(() => _shareServer = !value);
      AppToast.show(
        context,
        message: AppLocalizations.of(context)!.couldNotUpdateVisibility,
        icon: Icons.error_outline_rounded,
        color: AppTheme.error,
        duration: const Duration(seconds: 2),
      );
    } else {
      await widget.onRefresh();
    }
  }

  Future<void> _toggleAppearOffline(bool value) async {
    setState(() => _appearOffline = value);
    final updated = await UserService.updateMe(appearOffline: value);
    if (!mounted) return;
    if (updated == null) {
      setState(() => _appearOffline = !value);
      AppToast.show(
        context,
        message: AppLocalizations.of(context)!.couldNotUpdateVisibility,
        icon: Icons.error_outline_rounded,
        color: AppTheme.error,
        duration: const Duration(seconds: 2),
      );
    } else {
      await widget.onRefresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.me == null) return const ProfileLoadingBody();
    return RefreshIndicator(
      color: DsColor.accent,
      backgroundColor: DsColor.surface,
      onRefresh: widget.onRefresh,
      child: LayoutBuilder(
        builder: (context, box) {
          final l = AppLocalizations.of(context)!;
          final left = <Widget>[
            ProfileHero(me: widget.me!, onUpdated: widget.onRefresh),
            const SizedBox(height: DsSpace.section),
            ProfileSectionHeader(l.sectionMinecraftAccounts),
            const SizedBox(height: DsSpace.md),
            ProfileLinkedAccountsCard(
              me: widget.me!,
              onRefresh: widget.onRefresh,
            ),
            const SizedBox(height: DsSpace.section),
            ProfileSectionHeader(l.sectionSettings),
            const SizedBox(height: DsSpace.md),
            ProfileSettingsCard(
              appearOffline: _effectiveAppearOffline,
              onToggleAppearOffline: _toggleAppearOffline,
            ),
            const SizedBox(height: 8),
            ProfileServerVisibilityCard(
              shareServer: _effectiveShareServer,
              appearOffline: _effectiveAppearOffline,
              onToggleShareServer: _toggleShareServer,
            ),
          ];
          final right = <Widget>[
            ProfileDangerZoneCard(
              onSignOut: widget.onSignOut,
              onDeleteAccount: widget.onDeleteAccount,
            ),
          ];
          final padding = EdgeInsets.fromLTRB(
            DsSpace.gutter,
            DsSpace.lg,
            DsSpace.gutter,
            DsSpace.xxxl + BarInset.of(context),
          );
          if (box.maxWidth < 1000) {
            return ListView(
              padding: padding,
              children: [
                ...left,
                const SizedBox(height: DsSpace.section),
                ...right,
              ],
            );
          }
          return SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: padding,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Column(children: left)),
                const SizedBox(width: DsSpace.xl),
                Expanded(child: Column(children: right)),
              ],
            ),
          );
        },
      ),
    );
  }
}

class ProfileFriendsTab extends StatelessWidget {
  final List<FriendModel> friends;
  final bool loading;
  final Future<void> Function() onRefresh;
  final Future<void> Function(FriendModel) onRemove;
  final VoidCallback? onGoToHome;
  final VoidCallback? onGoToConnector;
  const ProfileFriendsTab({
    super.key,
    required this.friends,
    required this.loading,
    required this.onRefresh,
    required this.onRemove,
    this.onGoToHome,
    this.onGoToConnector,
  });

  @override
  Widget build(BuildContext context) {
    if (loading) return const ProfileLoadingBody();
    if (friends.isEmpty) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ProfileEmptyBody(
            icon: Icons.people_outline_rounded,
            message: AppLocalizations.of(context)!.noFriendsYet,
            sub: AppLocalizations.of(context)!.inviteFriendHint,
          ),
          const SizedBox(height: DsSpace.md),
          const InviteFriendButton(),
        ],
      );
    }

    final online = friends.where((f) => f.online).toList();
    final offline = friends.where((f) => !f.online).toList();

    return RefreshIndicator(
      color: AppTheme.accent,
      backgroundColor: AppTheme.surfaceRaised,
      onRefresh: onRefresh,
      child: LayoutBuilder(
        builder: (context, box) {
          final columns = box.maxWidth >= 900 ? 2 : 1;
          const gap = 8.0;
          final width = (box.maxWidth - 32 - gap * (columns - 1)) / columns;
          Widget grid(List<FriendModel> list) => Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final f in list)
                SizedBox(
                  width: width,
                  child: ProfileFriendTile(
                    friend: f,
                    onRemove: () => onRemove(f),
                    onGoToHome: onGoToHome,
                    onGoToConnector: onGoToConnector,
                  ),
                ),
            ],
          );
          return ListView(
            padding: BarInset.pad(
              context,
              const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            ),
            children: [
              const Align(
                alignment: Alignment.centerLeft,
                child: InviteFriendButton(tone: DsButtonTone.neutral),
              ),
              const SizedBox(height: 12),
              if (online.isNotEmpty) ...[
                ProfileSectionLabel(
                  AppLocalizations.of(
                    context,
                  )!.onlineFriendsLabel(online.length),
                ),
                const SizedBox(height: 8),
                grid(online),
                const SizedBox(height: 8),
              ],
              if (offline.isNotEmpty) ...[
                ProfileSectionLabel(
                  AppLocalizations.of(
                    context,
                  )!.offlineFriendsLabel(offline.length),
                ),
                const SizedBox(height: 8),
                grid(offline),
              ],
            ],
          );
        },
      ),
    );
  }
}

class ProfileRequestsTab extends StatelessWidget {
  final List<FriendRequest> requests;
  final bool loading;
  final Future<void> Function() onRefresh;
  final Future<void> Function(FriendRequest) onAccept;
  final Future<void> Function(FriendRequest) onDecline;
  const ProfileRequestsTab({
    super.key,
    required this.requests,
    required this.loading,
    required this.onRefresh,
    required this.onAccept,
    required this.onDecline,
  });

  @override
  Widget build(BuildContext context) {
    if (loading) return const ProfileLoadingBody();
    if (requests.isEmpty) {
      return ProfileEmptyBody(
        icon: Icons.mark_email_read_rounded,
        message: AppLocalizations.of(context)!.noPendingRequests,
        sub: AppLocalizations.of(context)!.requestsAppearHere,
      );
    }
    return RefreshIndicator(
      color: AppTheme.accent,
      backgroundColor: AppTheme.surfaceRaised,
      onRefresh: onRefresh,
      child: ListView.separated(
        padding: BarInset.pad(
          context,
          const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        ),
        itemCount: requests.length,
        separatorBuilder: (ctx, i) => const SizedBox(height: 8),
        itemBuilder: (_, i) => ProfileRequestTile(
          request: requests[i],
          onAccept: () => onAccept(requests[i]),
          onDecline: () => onDecline(requests[i]),
        ),
      ),
    );
  }
}
