import 'package:flutter/foundation.dart';

import '../models/chat_message.dart';
import '../models/db_connection.dart';
import '../services/api_client.dart';
import '../services/chat_service.dart';
import '../services/connection_service.dart';
import 'preferences.dart';
import 'workspace.dart';

/// Chat state and actions, kept out of the widgets.
class ChatController extends ChangeNotifier {
  ChatController(this.workspace);

  final Workspace workspace;
  final _chatService = ChatService();
  final _connectionService = ConnectionService();

  String? connectionId;
  String? conversationId;
  final List<ChatMessage> messages = [];

  /// The question currently being answered, shown immediately in the thread.
  String? pendingQuestion;
  bool loadingConversation = false;
  String? loadError;

  /// Schema metadata for the selected connection (names and types only), used for suggestions.
  Map<String, dynamic>? schema;
  bool schemaLoading = false;

  bool get sending => pendingQuestion != null;
  DbConnection? get connection => workspace.connectionById(connectionId);
  bool get canSend => connection != null && !sending && !loadingConversation;

  void selectConnection(String? id) {
    if (id == connectionId && conversationId == null) return;
    connectionId = id;
    _resetThread();
    _loadSchema();
  }

  void newChat() {
    _resetThread();
    notifyListeners();
  }

  /// Reloads suggestions after the user changes which tables a connection may use.
  void refreshSchema(String id) {
    if (id == connectionId) _loadSchema();
  }

  Future<void> openConversation(String id) async {
    loadingConversation = true;
    loadError = null;
    notifyListeners();
    try {
      final conversation = await _chatService.conversation(id);
      final changedConnection = conversation.connectionId != connectionId;
      conversationId = conversation.id;
      connectionId = conversation.connectionId;
      messages
        ..clear()
        ..addAll(conversation.messages);
      if (changedConnection) _loadSchema();
    } on ApiException catch (e) {
      loadError = e.message;
    } finally {
      loadingConversation = false;
      notifyListeners();
    }
  }

  /// Sends a question. Returns an error message if the request failed (the question is not lost).
  Future<String?> send(String text) async {
    final question = text.trim();
    if (question.isEmpty || !canSend) return null;
    pendingQuestion = question;
    notifyListeners();
    try {
      final reply = await _chatService.send(
        connectionId: connectionId!,
        conversationId: conversationId,
        message: question,
        aiInsights: Preferences.instance.aiInsights.value,
        language: Preferences.instance.language.value.value,
      );
      conversationId = reply.conversation.id;
      messages.addAll([reply.userMessage, reply.reply]);
      workspace.refreshConversations();
      return null;
    } on ApiException catch (e) {
      return e.message;
    } finally {
      pendingQuestion = null;
      notifyListeners();
    }
  }

  /// Re-asks the question that produced the assistant message at [index].
  Future<String?> retry(int index) {
    for (var i = index - 1; i >= 0; i--) {
      if (messages[i].isUser) return send(messages[i].content);
    }
    return Future.value(null);
  }

  /// Rates the answer with [messageId] 👍 ("up") / 👎 ("down"), or clears it (""). Returns an error message.
  Future<String?> rate(String messageId, String value, {String comment = ''}) async {
    final index = messages.indexWhere((m) => m.id == messageId);
    if (index < 0) return null;
    final previous = messages[index];
    messages[index] = previous.withFeedback(value);
    notifyListeners();
    try {
      await _chatService.rate(messageId, value, comment: comment);
      return null;
    } on ApiException catch (e) {
      messages[index] = previous;
      notifyListeners();
      return e.message;
    }
  }

  Future<void> deleteConversation() async {
    final id = conversationId;
    if (id == null) return;
    await workspace.deleteConversation(id);
    newChat();
  }

  void _resetThread() {
    conversationId = null;
    messages.clear();
    loadError = null;
  }

  Future<void> _loadSchema() async {
    final id = connectionId;
    schema = null;
    if (id == null || workspace.connectionById(id) == null) {
      notifyListeners();
      return;
    }
    schemaLoading = true;
    notifyListeners();
    try {
      final result = await _connectionService.schema(id);
      if (id == connectionId) schema = onlySelected(result);
    } on ApiException {
      // Suggestions fall back to generic ones.
    } finally {
      schemaLoading = false;
      notifyListeners();
    }
  }

  /// The schema limited to the tables the user allowed the app to use.
  static Map<String, dynamic> onlySelected(Map<String, dynamic> schema) {
    final key = schema.containsKey('collections') ? 'collections' : 'tables';
    final items = (schema[key] as List? ?? const []).where((item) => item['selected'] != false).toList();
    return {...schema, key: items};
  }

  /// Prompt suggestions built only from real table/collection and column names.
  List<String> get suggestions {
    final items = _schemaItems();
    if (items.isEmpty) {
      return const ['Count the total number of records', 'Show the 10 most recent records'];
    }
    final result = <String>[];
    for (final item in items.take(3)) {
      final name = item.name;
      final dateColumn = item.firstColumn((c, type) => _isDate(type));
      final measure = item.firstColumn((c, type) => _isNumeric(type) && _measureNames.any(c.toLowerCase().contains));
      if (measure != null) result.add('Show the top 10 $name by $measure');
      if (dateColumn != null) result.add('Find the most recent $name by $dateColumn');
      if (measure != null && dateColumn != null) result.add('Summarize $measure from $name by month');
      result.add('Count the total number of records in $name');
    }
    return result.toSet().take(5).toList();
  }

  static const _measureNames = [
    'price',
    'amount',
    'total',
    'revenue',
    'sales',
    'rating',
    'score',
    'quantity',
    'qty',
    'cost',
  ];

  static bool _isDate(String type) => RegExp(r'date|time', caseSensitive: false).hasMatch(type);
  static bool _isNumeric(String type) =>
      RegExp(r'int|dec|num|float|double|real|money', caseSensitive: false).hasMatch(type);

  List<_SchemaItem> _schemaItems() {
    final data = schema;
    if (data == null) return [];
    if (data['collections'] is List) {
      return [
        for (final c in data['collections'] as List)
          _SchemaItem(c['name'] as String, {
            for (final f in c['fields'] as List) f['name'] as String: (f['types'] as List).join(' '),
          }),
      ];
    }
    return [
      for (final t in (data['tables'] as List?) ?? [])
        _SchemaItem(t['name'] as String, {
          for (final c in t['columns'] as List) c['name'] as String: c['type'] as String,
        }),
    ];
  }
}

class _SchemaItem {
  final String name;
  final Map<String, String> columns;

  _SchemaItem(this.name, this.columns);

  String? firstColumn(bool Function(String name, String type) test) {
    for (final entry in columns.entries) {
      if (entry.key != '_id' && test(entry.key, entry.value)) return entry.key;
    }
    return null;
  }
}
