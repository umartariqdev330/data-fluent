import 'package:flutter/widgets.dart';

import '../models/conversation.dart';
import '../models/db_connection.dart';
import '../models/user.dart';
import '../services/api_client.dart';
import '../services/chat_service.dart';
import '../services/connection_service.dart';

/// Connections and conversations shared by the dashboard, connections and chat screens.
class Workspace extends ChangeNotifier {
  Workspace({required this.user});

  /// The signed-in user; replaced after profile edits.
  User user;
  final _connectionService = ConnectionService();
  final _chatService = ChatService();

  List<DbConnection> connections = [];
  List<Conversation> conversations = [];
  bool loading = false;
  bool loaded = false;
  String? error;
  final Set<String> testing = {};

  void updateUser(User updated) {
    user = updated;
    notifyListeners();
  }

  int get activeCount => connections.where((c) => c.lastTestOk == true).length;

  DbConnection? connectionById(String? id) {
    for (final connection in connections) {
      if (connection.id == id) return connection;
    }
    return null;
  }

  /// Most recent chat activity for a connection, derived from conversation history.
  DateTime? lastUsed(String connectionId) {
    DateTime? latest;
    for (final conversation in conversations) {
      if (conversation.connectionId == connectionId && (latest == null || conversation.updatedAt.isAfter(latest))) {
        latest = conversation.updatedAt;
      }
    }
    return latest;
  }

  Future<void> refresh() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      final results = await Future.wait([_connectionService.list(), _chatService.conversations()]);
      connections = results[0] as List<DbConnection>;
      conversations = results[1] as List<Conversation>;
    } on ApiException catch (e) {
      error = e.message;
    } finally {
      loading = false;
      loaded = true;
      notifyListeners();
    }
  }

  Future<void> refreshConversations() async {
    try {
      conversations = await _chatService.conversations();
      notifyListeners();
    } on ApiException {
      // Keep the current list; the next full refresh will retry.
    }
  }

  Future<ConnectionTestResult> testConnection(String id) async {
    testing.add(id);
    notifyListeners();
    try {
      final result = await _connectionService.test(id);
      final updated = await _connectionService.get(id);
      connections = [for (final c in connections) c.id == id ? updated : c];
      return result;
    } finally {
      testing.remove(id);
      notifyListeners();
    }
  }

  void upsertConnection(DbConnection connection) {
    final exists = connections.any((c) => c.id == connection.id);
    connections = exists
        ? [for (final c in connections) c.id == connection.id ? connection : c]
        : [connection, ...connections];
    notifyListeners();
  }

  Future<void> deleteConnection(String id) async {
    await _connectionService.delete(id);
    connections = connections.where((c) => c.id != id).toList();
    // Conversations survive, but they no longer point at a connection.
    await refreshConversations();
    notifyListeners();
  }

  Future<void> deleteConversation(String id) async {
    await _chatService.deleteConversation(id);
    conversations = conversations.where((c) => c.id != id).toList();
    notifyListeners();
  }
}

/// Makes the [Workspace] available to the widget tree and rebuilds dependents on change.
class WorkspaceScope extends InheritedNotifier<Workspace> {
  const WorkspaceScope({super.key, required Workspace workspace, required super.child}) : super(notifier: workspace);

  static Workspace of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<WorkspaceScope>()!.notifier!;

  /// Access without subscribing to rebuilds (for callbacks).
  static Workspace read(BuildContext context) => context.getInheritedWidgetOfExactType<WorkspaceScope>()!.notifier!;
}
