import 'package:material_ui/material_ui.dart';

import '../../models/moderation_status.dart';
import '../../theme/app_theme.dart';
import '../../theme/app_tokens.dart';

class ModerationBanner extends StatelessWidget {
  const ModerationBanner({super.key, required this.status});

  final ModerationStatus? status;

  @override
  Widget build(BuildContext context) {
    final s = status;
    if (s == null) return const SizedBox.shrink();

    final tone = AppTheme.warning;
    final body = s.message ?? s.reason;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: 0.10),
        borderRadius: AppRadius.medium,
        border: Border.all(color: tone.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.comments_disabled_rounded, color: tone, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (body != null && body.trim().isNotEmpty)
                  Text(
                    body,
                    style: TextStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 13,
                      height: 1.45,
                      fontWeight: FontWeight.w600,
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
