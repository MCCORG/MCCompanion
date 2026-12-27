import 'package:material_ui/material_ui.dart';

import '../design/design.dart';
import '../l10n/app_localizations.dart';
import '../services/auth_service.dart';
import '../services/comments_service.dart';
import 'components/app_toast.dart';
import 'report_user_sheet.dart';

class ServerComments extends StatefulWidget {
  final String host;
  const ServerComments({super.key, required this.host});

  @override
  State<ServerComments> createState() => _ServerCommentsState();
}

class _ServerCommentsState extends State<ServerComments> {
  final _ctrl = TextEditingController();
  List<ServerComment> _comments = const [];
  bool _enabled = true;
  bool _loading = true;
  bool _posting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final result = await CommentsService.fetch(widget.host);
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (result != null) {
        _comments = result.comments;
        _enabled = result.enabled;
      }
    });
  }

  Future<void> _post() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty || _posting) return;
    final l = AppLocalizations.of(context)!;
    setState(() {
      _posting = true;
      _error = null;
    });
    final (:comment, :error) = await CommentsService.post(widget.host, text);
    if (!mounted) return;
    setState(() {
      _posting = false;
      if (comment != null) {
        _comments = [..._comments, comment];
        _ctrl.clear();
        return;
      }
      if (error == 'comments_disabled') {
        _enabled = false;
        return;
      }
      _error = switch (error) {
        'email_not_verified' => l.commentsVerifyEmail,
        'chat_restricted' || 'account_banned' => l.commentsRestricted,
        _ => l.commentsFailed,
      };
    });
  }

  Future<void> _delete(ServerComment comment) async {
    final ok = await CommentsService.delete(comment.id);
    if (!mounted) return;
    if (ok) {
      setState(
        () => _comments = _comments.where((c) => c.id != comment.id).toList(),
      );
    } else {
      AppToast.show(
        context,
        message: AppLocalizations.of(context)!.commentsFailed,
        icon: Icons.error_outline_rounded,
        color: DsColor.danger,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading || !_enabled) return const SizedBox.shrink();
    final l = AppLocalizations.of(context)!;
    final me = AuthService.currentUser?.uid;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(l.commentsTitle, style: DsType.heading),
            if (_comments.isNotEmpty) ...[
              const SizedBox(width: DsSpace.sm),
              Text('${_comments.length}', style: DsType.caption),
            ],
          ],
        ),
        const SizedBox(height: DsSpace.md),
        if (_comments.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: DsSpace.md),
            child: Text(l.commentsEmpty, style: DsType.caption),
          )
        else
          DsCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < _comments.length; i++) ...[
                  if (i > 0) const DsDivider(),
                  _CommentTile(
                    comment: _comments[i],
                    own: me != null && _comments[i].uid == me,
                    onDelete: () => _delete(_comments[i]),
                    onReport: () => showReportUserSheet(
                      context,
                      _comments[i].username,
                      commentId: _comments[i].id,
                    ),
                  ),
                ],
              ],
            ),
          ),
        const SizedBox(height: DsSpace.md),
        if (me == null)
          Text(l.commentsSignIn, style: DsType.caption)
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: DsField(
                  controller: _ctrl,
                  hint: l.commentsHint,
                  maxLines: 3,
                  errorText: _error,
                  textInputAction: TextInputAction.newline,
                ),
              ),
              const SizedBox(width: DsSpace.sm),
              DsIconButton(
                icon: Icons.send_rounded,
                size: 48,
                color: DsColor.accent,
                onPressed: _posting ? null : _post,
              ),
            ],
          ),
      ],
    );
  }
}

class _CommentTile extends StatelessWidget {
  final ServerComment comment;
  final bool own;
  final VoidCallback onDelete;
  final VoidCallback onReport;

  const _CommentTile({
    required this.comment,
    required this.own,
    required this.onDelete,
    required this.onReport,
  });

  String _ago(AppLocalizations l) {
    final diff = DateTime.now().difference(comment.createdAt);
    if (diff.inMinutes < 2) return l.justNow;
    if (diff.inMinutes < 60) return l.minutesAgo(diff.inMinutes);
    if (diff.inHours < 24) return l.hoursAgo(diff.inHours);
    if (diff.inDays < 7) return l.daysAgo(diff.inDays);
    final d = comment.createdAt;
    return '${d.day}/${d.month}/${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final initial = comment.username.isEmpty
        ? '?'
        : comment.username.characters.first.toUpperCase();
    final avatar = comment.avatarUrl;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        DsSpace.lg,
        DsSpace.md,
        DsSpace.xs,
        DsSpace.md,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: DsColor.tint(DsColor.accent, 0.15),
            foregroundImage: avatar != null && avatar.isNotEmpty
                ? NetworkImage(avatar)
                : null,
            child: Text(
              initial,
              style: DsType.caption.copyWith(
                color: DsColor.accent,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: DsSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        '@${comment.username}',
                        style: DsType.label.copyWith(
                          color: DsColor.text,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: DsSpace.sm),
                    Text(_ago(l), style: DsType.caption),
                  ],
                ),
                const SizedBox(height: DsSpace.xxs),
                Text(comment.content, style: DsType.body),
              ],
            ),
          ),
          PopupMenuButton<String>(
            icon: Icon(
              Icons.more_horiz_rounded,
              size: 18,
              color: DsColor.textFaint,
            ),
            color: DsColor.surface,
            onSelected: (v) => v == 'delete' ? onDelete() : onReport(),
            itemBuilder: (_) => [
              if (own)
                PopupMenuItem(
                  value: 'delete',
                  child: Text(
                    l.delete,
                    style: DsType.label.copyWith(color: DsColor.danger),
                  ),
                )
              else
                PopupMenuItem(
                  value: 'report',
                  child: Text(
                    l.reportUser,
                    style: DsType.label.copyWith(color: DsColor.text),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
