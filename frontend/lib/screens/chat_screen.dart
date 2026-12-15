import 'package:flutter/material.dart';

import '../models/chat_message.dart';
import '../models/db_connection.dart';
import '../models/workspace_models.dart';
import '../services/api_client.dart';
import '../services/chat_service.dart';
import '../services/workspace_services.dart';
import '../state/chat_controller.dart';
import '../state/preferences.dart';
import '../state/workspace.dart';
import '../theme/app_theme.dart';
import '../theme/db_visuals.dart';
import '../utils/file_saver.dart';
import '../widgets/app_button.dart';
import '../widgets/app_logo.dart';
import '../widgets/chat/answer_dialogs.dart';
import '../widgets/chat/chat_composer.dart';
import '../widgets/chat/message_bubble.dart';
import '../widgets/conversation_tile.dart';
import '../widgets/db_widgets.dart';
import '../widgets/feedback.dart';
import '../widgets/schema_view.dart';
import '../widgets/skeleton.dart';
import 'connection_actions.dart';

/// The AI chat: pick a database, ask questions, see results.
class ChatScreen extends StatefulWidget {
  final ChatController controller;

  const ChatScreen({super.key, required this.controller});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _pinService = PinService();
  List<PinnedChart> _pins = [];
  int _itemCount = 0;

  ChatController get _chat => widget.controller;

  @override
  void initState() {
    super.initState();
    _chat.addListener(_scrollOnNewItems);
    _loadPins();
  }

  Future<void> _loadPins() async {
    try {
      final pins = await _pinService.list();
      if (mounted) setState(() => _pins = pins);
    } catch (_) {}
  }

  bool _isMessagePinned(ChatMessage message, String question) {
    return _pins.any((p) =>
        (p.query.isNotEmpty && message.query.isNotEmpty && p.query.trim() == message.query.trim()) ||
        (p.question.isNotEmpty && question.isNotEmpty && p.question.trim() == question.trim()));
  }

  PinnedChart? _getPinnedChart(ChatMessage message, String question) {
    try {
      return _pins.firstWhere((p) =>
          (p.query.isNotEmpty && message.query.isNotEmpty && p.query.trim() == message.query.trim()) ||
          (p.question.isNotEmpty && question.isNotEmpty && p.question.trim() == question.trim()));
    } catch (_) {
      return null;
    }
  }

  Future<void> _togglePin(ChatMessage message, String question) async {
    final pin = _getPinnedChart(message, question);
    if (pin != null) {
      try {
        await _pinService.unpin(pin.id);
        if (mounted) {
          setState(() {
            _pins.removeWhere((p) => p.id == pin.id);
          });
          showToast(context, 'Unpinned from dashboard');
        }
      } catch (e) {
        if (mounted) showToast(context, 'Failed to unpin', error: true);
      }
    } else {
      await showPinDialog(context, message, question);
      await _loadPins();
    }
  }

  @override
  void dispose() {
    _chat.removeListener(_scrollOnNewItems);
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollOnNewItems() {
    final count = _chat.messages.length + (_chat.sending ? 2 : 0);
    if (count == _itemCount) return;
    _itemCount = count;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _send([String? preset]) async {
    final typed = (preset ?? _input.text).trim();
    if (typed.isEmpty || !_chat.canSend) return;
    if (preset == null) _input.clear();
    final text = typed;
    final error = await _chat.send(text);
    if (error == null || !mounted) return;
    // Keep the question so nothing is lost; offer a one-tap retry.
    if (_input.text.trim().isEmpty) _input.text = text;
    showToast(
      context,
      error,
      error: true,
      actionLabel: 'Retry',
      onAction: () {
        _input.clear();
        _send(text);
      },
    );
  }

  Future<void> _downloadExcel(ChatMessage message) async {
    try {
      final bytes = await ChatService().exportExcel(message.id);
      final stamp = message.createdAt
          .toLocal()
          .toIso8601String()
          .substring(0, 16)
          .replaceAll(RegExp('[-:T]'), '');
      final path = await saveFile(
        '$reportFilePrefix-$stamp.xlsx',
        bytes,
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      );
      if (mounted) {
        showToast(
          context,
          path == null ? 'Excel report downloaded' : 'Excel report saved to $path',
        );
      }
    } on SaveCancelled {
      // The user closed the save screen.
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message, error: true);
    }
  }

  Future<void> _downloadPdf(ChatMessage message) async {
    try {
      final bytes = await ChatService().exportPdf(message.id);
      final stamp = message.createdAt.toLocal().toIso8601String().substring(0, 16).replaceAll(RegExp('[-:T]'), '');
      final path = await saveFile('$reportFilePrefix-$stamp.pdf', bytes, 'application/pdf');
      if (mounted) showToast(context, path == null ? 'PDF report downloaded' : 'PDF report saved to $path');
    } on SaveCancelled {
      // The user closed the save screen.
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message, error: true);
    }
  }

  Future<void> _rate(ChatMessage message, String value) async {
    var comment = '';
    if (value == 'down') {
      final text = await askFeedbackComment(context);
      if (text == null) return;
      comment = text;
    }
    final error = await _chat.rate(message.id, value, comment: comment);
    if (!mounted) return;
    if (error != null) {
      showToast(context, error, error: true);
    } else if (value.isNotEmpty) {
      showToast(context, 'Thanks for the feedback!');
    }
  }

  /// The question that produced the answer at [index].
  String _questionFor(int index) {
    for (var i = index - 1; i >= 0; i--) {
      if (_chat.messages[i].isUser) return _chat.messages[i].content;
    }
    return '';
  }

  AnswerActions _actionsFor(ChatMessage message, int index) {
    final connection = _chat.connection;
    final canReuse = message.status == MessageStatus.ok && message.result != null && message.query.isNotEmpty;
    final canCreate = canReuse && (connection?.canCreate ?? false);
    final question = _questionFor(index);
    final isPinned = _isMessagePinned(message, question);
    return AnswerActions(
      onRate: message.status == MessageStatus.clarification ? null : (value) => _rate(message, value),
      onPin: canReuse ? () => _togglePin(message, question) : null,
      isPinned: isPinned,
      onSchedule: canCreate ? () => showScheduleDialog(context, message, question) : null,
      onPdf: message.result != null ? () => _downloadPdf(message) : null,
      onShare: message.result != null ? () => showShareDialog(context, message) : null,
    );
  }

  Future<void> _retry(int index) async {
    final error = await _chat.retry(index);
    if (error != null && mounted) showToast(context, error, error: true);
  }

  Future<void> _deleteConversation() async {
    final confirmed = await confirmDestructive(
      context,
      title: 'Delete this conversation?',
      message: 'Its messages and results are removed from your history.',
    );
    if (!confirmed) return;
    await _chat.deleteConversation();
    if (mounted) showToast(context, 'Conversation deleted');
  }

  void _showSheet(Widget Function(BuildContext) builder) {
    final workspace = WorkspaceScope.read(context);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => WorkspaceScope(
        workspace: workspace,
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.7,
          builder: (_, scroll) =>
              PrimaryScrollController(controller: scroll, child: builder(sheetContext)),
        ),
      ),
    );
  }

  void _showHistory() => _showSheet(
        (sheet) => _HistoryPanel(
          controller: _chat,
          onSelected: () => Navigator.pop(sheet),
        ),
      );

  void _showSchema() {
    final schema = _chat.schema;
    if (schema == null) return;
    _showSheet(
      (_) => ListView(
        primary: true,
        padding: const EdgeInsets.all(Space.lg),
        children: [
          Text(
            _chat.connection?.dbType.isSql == false ? 'Collections' : 'Tables',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: Space.sm),
          SchemaView(schema: schema),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        _chat,
        Preferences.instance.showQuery,
        Preferences.instance.language,
      ]),
      builder: (context, _) => LayoutBuilder(
        builder: (context, constraints) {
          final showPanel = constraints.maxWidth >= 960;
          return Row(
            children: [
              if (showPanel)
                Container(
                  width: 290,
                  decoration: BoxDecoration(
                    color: AppColors.of(context).sidebar,
                    border: Border(
                      right: BorderSide(color: AppColors.of(context).border),
                    ),
                  ),
                  child: _HistoryPanel(controller: _chat),
                ),
              Expanded(
                child: Column(
                  children: [
                    _ChatHeader(
                      controller: _chat,
                      showHistoryButton: !showPanel,
                      onHistory: _showHistory,
                      onDelete: _deleteConversation,
                      onNewChat: _chat.newChat,
                    ),
                    Expanded(child: _body(context)),
                    if (_chat.connection != null &&
                        _chat.messages.isNotEmpty &&
                        !_chat.sending)
                      _SuggestionStrip(
                        suggestions: _chat.suggestions,
                        onTap: _send,
                      ),
                    ChatComposer(
                      controller: _input,
                      enabled: _chat.connection != null && !_chat.loadingConversation,
                      sending: _chat.sending,
                      hint: _chat.connection == null
                          ? 'Choose a data source above to start…'
                          : 'Ask about your data in plain English…',
                      onSend: _send,
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _body(BuildContext context) {
    final workspace = WorkspaceScope.of(context);
    if (!workspace.loaded || _chat.loadingConversation) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_chat.loadError != null) {
      return ErrorState(message: _chat.loadError!, onRetry: _chat.newChat);
    }
    if (workspace.connections.isEmpty && _chat.messages.isEmpty) {
      return EmptyState(
        icon: Icons.add_link_rounded,
        title: 'Connect a database to start chatting',
        message:
            'Add MySQL, PostgreSQL, SQL Server or MongoDB, then ask questions in plain English.',
        action: AppButton(
          label: 'Connect database',
          icon: Icons.add_rounded,
          onPressed: () => ConnectionActions.create(context),
        ),
      );
    }
    if (_chat.messages.isEmpty && !_chat.sending) {
      return _Welcome(
        controller: _chat,
        onSuggestion: _send,
        onBrowseSchema: _showSchema,
      );
    }
    return _thread();
  }

  Widget _thread() {
    final messages = _chat.messages;
    final items = <Widget>[
      for (var i = 0; i < messages.length; i++) _messageWidget(messages[i], i),
      if (_chat.pendingQuestion != null) ...[
        UserBubble(text: _chat.pendingQuestion!),
        const PendingAnswer(),
      ],
    ];
    return SelectionArea(
      child: ListView.separated(
        controller: _scroll,
        padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.xl),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(height: Space.xl),
        itemBuilder: (_, i) => Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: items[i],
          ),
        ),
      ),
    );
  }

  Widget _messageWidget(ChatMessage message, int index) {
    if (message.isUser) {
      return UserBubble(text: message.content, time: message.createdAt);
    }
    return AssistantMessage(
      message: message,
      onRetry: message.status == MessageStatus.error && _chat.canSend
          ? () => _retry(index)
          : null,
      onDownloadExcel: () => _downloadExcel(message),
      actions: _actionsFor(message, index),
      showQuery: Preferences.instance.showQuery.value,
    );
  }
}

// ---------------------------------------------------------------------------
// CHAT HEADER + DATABASE SWITCHER
// ---------------------------------------------------------------------------
class _ChatHeader extends StatelessWidget {
  final ChatController controller;
  final bool showHistoryButton;
  final VoidCallback onHistory;
  final VoidCallback onDelete;
  final VoidCallback onNewChat;

  const _ChatHeader({
    required this.controller,
    required this.showHistoryButton,
    required this.onHistory,
    required this.onDelete,
    required this.onNewChat,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final app = AppColors.of(context);
    final workspace = WorkspaceScope.of(context);
    final connection = controller.connection;
    final orphaned = controller.conversationId != null && connection == null;
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(bottom: BorderSide(color: app.border)),
      ),
      padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.sm, Space.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Stack(
                alignment: Alignment.bottomRight,
                children: [
                  const AppLogo(size: 40, showName: false),
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: app.success,
                      shape: BoxShape.circle,
                      border: Border.all(color: theme.colorScheme.surface, width: 2),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      appName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    Text(
                      controller.sending ? 'Looking into your data…' : 'Ready to answer',
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: controller.sending ? theme.colorScheme.primary : app.muted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'New chat',
                icon: const Icon(Icons.add_comment_outlined, size: 21),
                onPressed: controller.sending ? null : onNewChat,
              ),
              if (showHistoryButton)
                IconButton(
                  tooltip: 'Chat history',
                  icon: const Icon(Icons.history_rounded, size: 21),
                  onPressed: onHistory,
                ),
              PopupMenuButton<String>(
                tooltip: 'More actions',
                icon: const Icon(Icons.more_vert_rounded, size: 21),
                onSelected: (value) => switch (value) {
                  'new' => onNewChat(),
                  'delete' => onDelete(),
                  _ => ConnectionActions.open(context, connection!),
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'new',
                    enabled: controller.messages.isNotEmpty && !controller.sending,
                    child: const Row(
                      children: [Icon(Icons.add_rounded, size: 18), SizedBox(width: 8), Text('New chat')],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'details',
                    enabled: connection != null,
                    child: const Row(
                      children: [Icon(Icons.tune_rounded, size: 18), SizedBox(width: 8), Text('Connection details')],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    enabled: controller.conversationId != null && !controller.sending,
                    child: Row(
                      children: [
                        Icon(Icons.delete_outline_rounded, size: 18, color: theme.colorScheme.error),
                        const SizedBox(width: 8),
                        Text('Delete conversation', style: TextStyle(color: theme.colorScheme.error)),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: Space.md),
          Align(
            alignment: Alignment.centerLeft,
            child: _DatabaseSwitcher(
              connections: workspace.connections,
              selected: connection,
              enabled: !controller.sending,
              onSelected: controller.selectConnection,
            ),
          ),
          if (orphaned) ...[
            const SizedBox(height: Space.sm),
            const StatusBanner(
              "This conversation's database was deleted. Choose another database to start a new chat.",
              tone: BannerTone.info,
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// DATABASE SWITCHER
// ---------------------------------------------------------------------------
class _DatabaseSwitcher extends StatelessWidget {
  final List<DbConnection> connections;
  final DbConnection? selected;
  final bool enabled;
  final ValueChanged<String> onSelected;

  const _DatabaseSwitcher({
    required this.connections,
    required this.selected,
    required this.enabled,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final app = AppColors.of(context);
    final current = selected;

    final dotColor = switch (current?.lastTestOk) {
      true => app.success,
      false => theme.colorScheme.error,
      null => app.muted,
    };

    return PopupMenuButton<String>(
      tooltip: 'Switch database',
      enabled: enabled && connections.isNotEmpty,
      position: PopupMenuPosition.under,
      onSelected: onSelected,
      itemBuilder: (_) => [
        for (final c in connections)
          PopupMenuItem(
            value: c.id,
            child: Row(
              children: [
                DbIcon(c.dbType, size: 26),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(c.name, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text(c.dbType.label, style: TextStyle(fontSize: 11, color: app.muted)),
                    ],
                  ),
                ),
                if (c.id == current?.id) Icon(Icons.check_rounded, size: 18, color: theme.colorScheme.primary),
              ],
            ),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.fromLTRB(6, 5, 10, 5),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: Radii.pill,
          border: Border.all(color: theme.colorScheme.primary.withValues(alpha: 0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (current != null)
              DbIcon(current.dbType, size: 24)
            else
              Icon(Icons.storage_rounded, size: 18, color: theme.colorScheme.primary),
            const SizedBox(width: Space.sm),
            Flexible(
              child: Text(
                current == null ? 'Choose data source' : current.name,
                style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (current != null) ...[
              const SizedBox(width: 6),
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(shape: BoxShape.circle, color: dotColor),
              ),
            ],
            const SizedBox(width: 4),
            Icon(Icons.expand_more_rounded, size: 18, color: theme.colorScheme.primary),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// WELCOME (EMPTY CHAT)
// ---------------------------------------------------------------------------
class _Welcome extends StatelessWidget {
  final ChatController controller;
  final ValueChanged<String> onSuggestion;
  final VoidCallback onBrowseSchema;

  const _Welcome({required this.controller, required this.onSuggestion, required this.onBrowseSchema});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final app = AppColors.of(context);
    final connection = controller.connection;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Greeting card in brand orange.
              Container(
                padding: const EdgeInsets.all(Space.xl),
                decoration: BoxDecoration(
                  gradient: Brand.gradient,
                  borderRadius: Radii.xlarge,
                  boxShadow: [
                    BoxShadow(color: Brand.orange.withValues(alpha: 0.3), blurRadius: 30, offset: const Offset(0, 12)),
                  ],
                ),
                child: Row(
                  children: [
                    const AppLogo(size: 56, showName: false, onBrand: true),
                    const SizedBox(width: Space.lg),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Ask $appName anything',
                            style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            appTagline,
                            style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 13.5, height: 1.4),
                          ),
                          const SizedBox(height: Space.md),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.2),
                              borderRadius: Radii.pill,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  connection == null ? Icons.info_outline_rounded : Icons.lock_outline_rounded,
                                  size: 13,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    connection == null
                                        ? 'Choose a data source above to begin'
                                        : '${connection.name} · read-only',
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (connection != null) ...[
                const SizedBox(height: Space.xl),
                Text('Try asking', style: theme.textTheme.titleMedium),
                const SizedBox(height: 2),
                Text(
                  'Tap a question, or type your own below. English, Urdu and Roman Urdu all work.',
                  style: theme.textTheme.bodySmall?.copyWith(color: app.muted),
                ),
                const SizedBox(height: Space.md),
                _suggestions(context),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _suggestions(BuildContext context) {
    if (controller.schemaLoading) {
      return const Column(
        children: [
          Skeleton(height: 52),
          SizedBox(height: Space.sm),
          Skeleton(height: 52),
          SizedBox(height: Space.sm),
          Skeleton(height: 52),
        ],
      );
    }

    final theme = Theme.of(context);
    final app = AppColors.of(context);
    final isSql = controller.connection?.dbType.isSql ?? true;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < controller.suggestions.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.sm),
            child: Material(
              color: theme.colorScheme.surface,
              shape: RoundedRectangleBorder(borderRadius: Radii.medium, side: BorderSide(color: app.border)),
              child: InkWell(
                borderRadius: Radii.medium,
                onTap: controller.canSend ? () => onSuggestion(controller.suggestions[i]) : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.md),
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: Brand.tiles[i % Brand.tiles.length].withValues(alpha: 0.12),
                          borderRadius: Radii.small,
                        ),
                        child: Icon(
                          const [
                            Icons.trending_up_rounded,
                            Icons.leaderboard_rounded,
                            Icons.calendar_month_rounded,
                            Icons.pie_chart_rounded,
                          ][i % 4],
                          size: 18,
                          color: Brand.tiles[i % Brand.tiles.length],
                        ),
                      ),
                      const SizedBox(width: Space.md),
                      Expanded(
                        child: Text(
                          controller.suggestions[i],
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                        ),
                      ),
                      Icon(Icons.north_east_rounded, size: 16, color: theme.colorScheme.primary),
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (controller.schema != null) ...[
          const SizedBox(height: Space.sm),
          Center(
            child: TextButton.icon(
              onPressed: onBrowseSchema,
              icon: const Icon(Icons.schema_rounded, size: 18),
              label: Text(isSql ? 'See which tables I can use' : 'See which collections I can use'),
            ),
          ),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// HISTORY PANEL (SIDEBAR OR BOTTOM SHEET)
// ---------------------------------------------------------------------------
class _HistoryPanel extends StatelessWidget {
  final ChatController controller;
  final VoidCallback? onSelected;

  const _HistoryPanel({required this.controller, this.onSelected});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final workspace = WorkspaceScope.of(context);
    final conversations = workspace.conversations;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.sm, Space.sm),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Conversations',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'New Chat',
                icon: const Icon(Icons.add_rounded, size: 20),
                onPressed: controller.sending
                    ? null
                    : () {
                        controller.newChat();
                        onSelected?.call();
                      },
              ),
            ],
          ),
        ),
        Expanded(
          child: !workspace.loaded
              ? const Padding(
                  padding: EdgeInsets.all(Space.lg),
                  child: Column(
                    children: [
                      Skeleton(),
                      SizedBox(height: Space.md),
                      Skeleton(),
                    ],
                  ),
                )
              : conversations.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(Space.lg),
                      child: Text(
                        'Your conversations will appear here.',
                        style: TextStyle(color: AppColors.of(context).muted),
                      ),
                    )
                  : ListView.builder(
                      primary: onSelected != null,
                      padding: const EdgeInsets.symmetric(horizontal: Space.sm),
                      itemCount: conversations.length,
                      itemBuilder: (context, i) {
                        final conversation = conversations[i];
                        return ConversationTile(
                          conversation: conversation,
                          selected: conversation.id == controller.conversationId,
                          onTap: controller.sending
                              ? () {}
                              : () {
                                  controller.openConversation(conversation.id);
                                  onSelected?.call();
                                },
                          onDelete: () async {
                            final confirmed = await confirmDestructive(
                              context,
                              title: 'Delete this conversation?',
                              message: '"${conversation.title}"',
                            );
                            if (!confirmed) return;
                            if (conversation.id == controller.conversationId) {
                              await controller.deleteConversation();
                            } else {
                              await workspace.deleteConversation(conversation.id);
                            }
                          },
                        );
                      },
                    ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// HORIZONTAL SUGGESTION STRIP (ABOVE COMPOSER DURING ACTIVE CHAT)
// ---------------------------------------------------------------------------
class _SuggestionStrip extends StatelessWidget {
  final List<String> suggestions;
  final ValueChanged<String> onTap;

  const _SuggestionStrip({required this.suggestions, required this.onTap});

  @override
  Widget build(BuildContext context) {
    if (suggestions.isEmpty) return const SizedBox.shrink();
    final primary = Theme.of(context).colorScheme.primary;

    return SizedBox(
      height: 44,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: Space.lg),
        scrollDirection: Axis.horizontal,
        itemCount: suggestions.length,
        separatorBuilder: (_, _) => const SizedBox(width: Space.sm),
        itemBuilder: (context, i) => ActionChip(
          avatar: Icon(Icons.bolt_rounded, size: 16, color: primary),
          label: Text(
            suggestions[i],
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
          ),
          backgroundColor: Theme.of(context).colorScheme.surface,
          shape: StadiumBorder(
            side: BorderSide(
              color: AppColors.of(context).border,
            ),
          ),
          onPressed: () => onTap(suggestions[i]),
        ),
      ),
    );
  }
}
