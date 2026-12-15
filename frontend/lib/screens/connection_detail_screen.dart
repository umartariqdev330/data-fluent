import 'package:flutter/material.dart';

import '../models/db_connection.dart';
import '../services/api_client.dart';
import '../services/connection_service.dart';
import '../state/workspace.dart';
import '../theme/app_theme.dart';
import '../theme/db_visuals.dart';
import '../utils/formatters.dart';
import '../widgets/app_button.dart';
import '../widgets/app_logo.dart';
import '../widgets/db_widgets.dart';
import '../widgets/feedback.dart';
import '../widgets/page_layout.dart';
import '../widgets/schema_view.dart';
import '../widgets/skeleton.dart';
import 'app_shell.dart';
import 'connection_actions.dart';
import 'table_selection_screen.dart';

class ConnectionDetailScreen extends StatefulWidget {
  final String connectionId;

  const ConnectionDetailScreen({super.key, required this.connectionId});

  @override
  State<ConnectionDetailScreen> createState() => _ConnectionDetailScreenState();
}

class _ConnectionDetailScreenState extends State<ConnectionDetailScreen> {
  final _service = ConnectionService();
  Future<Map<String, dynamic>>? _schema;
  Future<List<String>>? _databases;

  @override
  Widget build(BuildContext context) {
    final workspace = WorkspaceScope.of(context);
    final connection = workspace.connectionById(widget.connectionId);

    if (connection == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(
          icon: Icons.link_off,
          title: 'Connection not found',
          message: 'It may have been deleted.',
        ),
      );
    }
    final testing = workspace.testing.contains(connection.id);

    return Scaffold(
      appBar: AppBar(
        title: Text(connection.name),
        actions: [
          if (connection.canManage) ...[
            IconButton(
              tooltip: 'Edit',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () async {
                await ConnectionActions.edit(context, connection);
                // Edits can change what the server sees, so drop the cached explorer data.
                setState(() {
                  _schema = null;
                  _databases = null;
                });
              },
            ),
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (await ConnectionActions.delete(context, connection) &&
                    context.mounted) {
                  Navigator.pop(context);
                }
              },
            ),
          ],
          const SizedBox(width: Space.sm),
        ],
      ),
      body: PageBody(
        maxWidth: 820,
        children: [
          _header(context, connection, testing),
          const SizedBox(height: Space.xl),
          _detailsCard(context, workspace, connection),
          const SizedBox(height: Space.md),
          if (connection.canManage && connection.dbType != DbType.file)
            _SchemaAccessCard(
              connection: connection,
              onChooseTables: () async {
                await pushPage(
                  context,
                  TableSelectionScreen(connectionId: connection.id),
                );
                setState(
                  () => _schema = null,
                ); // selection changed; reload the explorer on demand
              },
              onEditLimits: () => ConnectionActions.edit(context, connection),
            ),
          const SectionHeader('Explore'),
          if (connection.canManage && connection.dbType != DbType.file) ...[
            _LazyCard<List<String>>(
              title: 'Databases on this server',
              icon: Icons.dns_outlined,
              future: _databases,
              onLoad: () => setState(
                () => _databases = _service.databases(connection.id),
              ),
              builder: (databases) => Wrap(
                spacing: Space.sm,
                runSpacing: Space.sm,
                children: [
                  for (final name in databases) Chip(label: Text(name)),
                ],
              ),
            ),
            const SizedBox(height: Space.md),
          ],
          _LazyCard<Map<String, dynamic>>(
            title: connection.dbType.isSql
                ? 'Tables and columns'
                : 'Collections and fields',
            icon: Icons.schema_outlined,
            future: _schema,
            onLoad: () =>
                setState(() => _schema = _service.schema(connection.id)),
            builder: (schema) => SchemaView(schema: schema),
          ),
        ],
      ),
    );
  }

  Widget _header(BuildContext context, DbConnection connection, bool testing) {
    final theme = Theme.of(context);
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      runSpacing: Space.md,
      spacing: Space.lg,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            DbIcon(connection.dbType, size: 48),
            const SizedBox(width: Space.md),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(connection.name, style: theme.textTheme.titleLarge),
                const SizedBox(height: Space.xs),
                Row(
                  children: [
                    Text(
                      connection.dbType.fullName,
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(width: Space.sm),
                    StatusIndicator(
                      ok: connection.lastTestOk,
                      testing: testing,
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [
            AppButton.secondary(
              label: 'Test connection',
              icon: Icons.network_check,
              loading: testing,
              onPressed: () => ConnectionActions.test(context, connection),
            ),
            AppButton(
              label: 'Open chat',
              icon: Icons.chat_bubble_outline,
              onPressed: () => ConnectionActions.chat(context, connection),
            ),
          ],
        ),
      ],
    );
  }

  Widget _detailsCard(
    BuildContext context,
    Workspace workspace,
    DbConnection connection,
  ) {
    final lastUsed = workspace.lastUsed(connection.id);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Column(
          children: [
            _Detail(
              'Host',
              connection.useSrv
                  ? '${connection.host} (DNS seed list)'
                  : connection.host,
              mono: true,
            ),
            if (!connection.useSrv)
              _Detail('Port', '${connection.port}', mono: true),
            _Detail('Database', connection.databaseName, mono: true),
            _Detail(
              'Username',
              connection.username.isEmpty ? '—' : connection.username,
            ),
            _Detail(
              'Password',
              connection.hasPassword ? 'Saved, encrypted' : 'None',
            ),
            _Detail('SSL/TLS', connection.useSsl ? 'Required' : 'Not required'),
            if (connection.dbType == DbType.mongodb &&
                connection.authSource.isNotEmpty)
              _Detail('Auth database', connection.authSource),
            _Detail(
              'Last tested',
              connection.lastTestedAt == null
                  ? 'Never'
                  : timeAgo(connection.lastTestedAt!),
            ),
            _Detail(
              'Last used',
              lastUsed == null ? 'Never' : timeAgo(lastUsed),
            ),
          ],
        ),
      ),
    );
  }
}

class _Detail extends StatelessWidget {
  final String label;
  final String value;
  final bool mono;

  const _Detail(this.label, this.value, {this.mono = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(
              label,
              style: TextStyle(color: AppColors.of(context).muted),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: mono ? monoFont.copyWith(fontSize: 13) : null,
            ),
          ),
        ],
      ),
    );
  }
}

/// A card whose content is fetched only when the user asks for it.
class _LazyCard<T> extends StatelessWidget {
  final String title;
  final IconData icon;
  final Future<T>? future;
  final VoidCallback onLoad;
  final Widget Function(T data) builder;

  const _LazyCard({
    required this.title,
    required this.icon,
    required this.future,
    required this.onLoad,
    required this.builder,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: AppColors.of(context).muted),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                TextButton(
                  onPressed: onLoad,
                  child: Text(future == null ? 'Load' : 'Refresh'),
                ),
              ],
            ),
            if (future != null)
              FutureBuilder<T>(
                future: future,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Padding(
                      padding: EdgeInsets.all(Space.sm),
                      child: Column(
                        children: [
                          Skeleton(),
                          SizedBox(height: Space.sm),
                          Skeleton(),
                        ],
                      ),
                    );
                  }
                  if (snapshot.hasError) {
                    final error = snapshot.error;
                    return StatusBanner(
                      error is ApiException
                          ? error.message
                          : 'Could not load this information.',
                    );
                  }
                  return Padding(
                    padding: const EdgeInsets.only(top: Space.sm),
                    child: builder(snapshot.data as T),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

/// Which tables the app may use and the schema limits, with shortcuts to change them.
class _SchemaAccessCard extends StatelessWidget {
  final DbConnection connection;
  final VoidCallback onChooseTables;
  final VoidCallback onEditLimits;

  const _SchemaAccessCard({
    required this.connection,
    required this.onChooseTables,
    required this.onEditLimits,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = AppColors.of(context).muted;
    final isSql = connection.dbType.isSql;
    final noun = isSql ? 'tables' : 'collections';
    final limits = connection.limits;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.rule_folder_outlined, size: 18, color: muted),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: Text(
                    '${isSql ? 'Tables' : 'Collections'} used by $appName',
                    style: theme.textTheme.titleSmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.sm),
            Text(
              connection.usesAllTables
                  ? 'All $noun, including new ones added later.'
                  : '${plural(connection.allowedTables.length, isSql ? 'selected table' : 'selected collection')}. '
                        'Other $noun are hidden from the AI and can\'t be queried.',
            ),
            const SizedBox(height: Space.xs),
            Text(
              'Reads up to ${limits.maxSchemaTables} $noun · sends up to ${limits.maxPromptTables} to the AI per question'
              '${isSql ? '' : ' · samples ${limits.sampleSize} documents'}',
              style: theme.textTheme.bodySmall?.copyWith(color: muted),
            ),
            const SizedBox(height: Space.md),
            Wrap(
              spacing: Space.sm,
              runSpacing: Space.sm,
              children: [
                AppButton(
                  label: 'Choose $noun',
                  icon: Icons.checklist,
                  onPressed: onChooseTables,
                ),
                AppButton.secondary(
                  label: 'Edit limits',
                  icon: Icons.tune,
                  onPressed: onEditLimits,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
