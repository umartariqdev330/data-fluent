import 'package:flutter/material.dart';

import '../models/conversation.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import 'db_widgets.dart';

/// One past conversation in a list.
class ConversationTile extends StatelessWidget {
  final Conversation conversation;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onDelete;

  const ConversationTile({
    super.key,
    required this.conversation,
    required this.onTap,
    this.selected = false,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      selected: selected,
      selectedTileColor: theme.colorScheme.primary.withValues(alpha: 0.08),
      shape: RoundedRectangleBorder(borderRadius: Radii.small),
      contentPadding: const EdgeInsets.symmetric(horizontal: Space.md),
      leading: ExcludeSemantics(child: DbIcon(conversation.dbType, size: 32)),
      title: Text(conversation.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodyMedium),
      subtitle: Text(
        '${conversation.connectionName} · ${timeAgo(conversation.updatedAt)}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
      ),
      trailing: onDelete == null
          ? null
          : IconButton(
              tooltip: 'Delete conversation',
              icon: const Icon(Icons.delete_outline, size: 18),
              onPressed: onDelete,
            ),
      onTap: onTap,
    );
  }
}
