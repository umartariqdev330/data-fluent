import 'package:flutter/material.dart';

import '../models/conversation.dart';
import '../services/api_client.dart';
import '../state/workspace.dart';
import '../theme/app_theme.dart';
import '../widgets/app_button.dart';
import '../widgets/conversation_tile.dart';
import '../widgets/feedback.dart';
import '../widgets/page_layout.dart';
import '../widgets/skeleton.dart';
import 'app_shell.dart';

/// All past conversations, searchable; tap one to continue it in the chat.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _delete(Workspace workspace, Conversation conversation) async {
    final confirmed = await confirmDestructive(
      context,
      title: 'Delete this conversation?',
      message: '"${conversation.title}" and its results will be removed from your history.',
    );
    if (!confirmed) return;
    try {
      await workspace.deleteConversation(conversation.id);
      if (mounted) showToast(context, 'Conversation deleted');
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final workspace = WorkspaceScope.of(context);
    final shell = AppShell.of(context);
    final query = _search.text.trim().toLowerCase();
    final results = workspace.conversations
        .where((c) => query.isEmpty || '${c.title} ${c.connectionName}'.toLowerCase().contains(query))
        .toList();

    return PageBody(
      maxWidth: 820,
      onRefresh: workspace.refresh,
      children: [
        PageHeader(
          title: 'History',
          subtitle: 'Pick up any previous conversation.',
          actions: [AppButton(label: 'New chat', icon: Icons.add, onPressed: () => shell.openNewChat())],
        ),
        if (workspace.conversations.isNotEmpty) ...[
          TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'Search conversations',
              prefixIcon: Icon(Icons.search, size: 20),
            ),
          ),
          const SizedBox(height: Space.lg),
        ],
        if (!workspace.loaded)
          const Column(
            children: [
              SkeletonCard(),
              SizedBox(height: Space.md),
              SkeletonCard(),
            ],
          )
        else if (workspace.conversations.isEmpty)
          const EmptyState(
            icon: Icons.history,
            title: 'No conversations yet',
            message: 'Your chats will appear here.',
          )
        else if (results.isEmpty)
          const EmptyState(icon: Icons.search_off, title: 'No matches', message: 'Try a different search.')
        else
          Card(
            child: Padding(
              padding: const EdgeInsets.all(Space.sm),
              child: Column(
                children: [
                  for (final conversation in results)
                    ConversationTile(
                      conversation: conversation,
                      onTap: () => shell.openChat(conversationId: conversation.id),
                      onDelete: () => _delete(workspace, conversation),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
