import 'package:flutter/material.dart';

import '../models/db_connection.dart';
import '../services/api_client.dart';
import '../services/connection_service.dart';
import '../state/workspace.dart';
import '../widgets/connection_card.dart';
import '../widgets/feedback.dart';
import 'app_shell.dart';
import 'connection_detail_screen.dart';
import 'connection_wizard_screen.dart';

/// Connection actions shared by the dashboard, connections list and detail screens.
abstract final class ConnectionActions {
  static Future<void> create(BuildContext context) => pushPage(context, const ConnectionWizardScreen());

  static Future<void> edit(BuildContext context, DbConnection connection) async {
    if (connection.dbType == DbType.file) return _rename(context, connection);
    await pushPage(context, ConnectionWizardScreen(existing: connection));
  }

  /// Uploaded files have no server settings; only their name can change.
  static Future<void> _rename(BuildContext context, DbConnection connection) async {
    final name = TextEditingController(text: connection.name);
    final save = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rename data source'),
        content: TextField(controller: name, autofocus: true, decoration: const InputDecoration(labelText: 'Name')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Save')),
        ],
      ),
    );
    if (save != true || name.text.trim().isEmpty || !context.mounted) return;
    try {
      final updated = await ConnectionService().rename(connection.id, name.text.trim());
      if (context.mounted) WorkspaceScope.read(context).upsertConnection(updated);
    } on ApiException catch (e) {
      if (context.mounted) showToast(context, e.message, error: true);
    }
  }

  static Future<void> open(BuildContext context, DbConnection connection) =>
      pushPage(context, ConnectionDetailScreen(connectionId: connection.id));

  static void chat(BuildContext context, DbConnection connection) {
    final shell = AppShell.of(context);
    Navigator.of(context).popUntil((route) => route.isFirst);
    shell.openChat(connectionId: connection.id);
  }

  static Future<void> test(BuildContext context, DbConnection connection) async {
    try {
      final result = await WorkspaceScope.read(context).testConnection(connection.id);
      if (context.mounted) {
        showToast(context, result.ok ? '${connection.name}: connection successful' : result.message, error: !result.ok);
      }
    } on ApiException catch (e) {
      if (context.mounted) showToast(context, e.message, error: true);
    }
  }

  /// Returns true when the connection was deleted.
  static Future<bool> delete(BuildContext context, DbConnection connection) async {
    final confirmed = await confirmDestructive(
      context,
      title: 'Delete "${connection.name}"?',
      message:
          'The saved credentials are removed. Past conversations stay in your history, '
          'but you can no longer query this database.',
    );
    if (!confirmed || !context.mounted) return false;
    try {
      await WorkspaceScope.read(context).deleteConnection(connection.id);
      if (context.mounted) showToast(context, 'Connection deleted');
      return true;
    } on ApiException catch (e) {
      if (context.mounted) showToast(context, e.message, error: true);
      return false;
    }
  }

  static Widget card(BuildContext context, Workspace workspace, DbConnection connection) {
    return ConnectionCard(
      connection: connection,
      lastUsed: workspace.lastUsed(connection.id),
      testing: workspace.testing.contains(connection.id),
      onOpen: () => open(context, connection),
      onChat: () => chat(context, connection),
      onTest: () => test(context, connection),
      onEdit: connection.canManage ? () => edit(context, connection) : null,
      onDelete: connection.canManage ? () => delete(context, connection) : null,
    );
  }
}
