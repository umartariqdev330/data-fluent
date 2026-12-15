import 'package:flutter/material.dart';

import '../models/db_connection.dart';
import '../state/workspace.dart';
import '../theme/app_theme.dart';
import '../theme/db_visuals.dart';
import '../widgets/app_button.dart';
import '../widgets/app_logo.dart';
import '../widgets/db_widgets.dart';
import '../widgets/feedback.dart';
import '../widgets/page_layout.dart';
import '../widgets/skeleton.dart';
import 'connection_actions.dart';

/// All saved connections with quick health ribbon, live search and engine filters.
class ConnectionsScreen extends StatefulWidget {
  const ConnectionsScreen({super.key});

  @override
  State<ConnectionsScreen> createState() => _ConnectionsScreenState();
}

class _ConnectionsScreenState extends State<ConnectionsScreen> {
  final _search = TextEditingController();
  DbType? _type;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<DbConnection> _filter(List<DbConnection> connections) {
    final query = _search.text.trim().toLowerCase();
    return connections.where((c) {
      final matchesType = _type == null || c.dbType == _type;
      final matchesText = query.isEmpty ||
          '${c.name} ${c.host} ${c.databaseName} ${c.dbType.label}'
              .toLowerCase()
              .contains(query);
      return matchesType && matchesText;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final workspace = WorkspaceScope.of(context);
    final results = _filter(workspace.connections);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;

    return PageBody(
      onRefresh: workspace.refresh,
      children: [
        // Page Header with Custom Connect Button
        Padding(
          padding: const EdgeInsets.only(bottom: Space.lg),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Your data sources',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Databases and spreadsheets $appName can answer questions from.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Space.md),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: Brand.gradient,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: primary.withValues(alpha: 0.35),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: ElevatedButton.icon(
                  onPressed: () => ConnectionActions.create(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    shadowColor: Colors.transparent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text(
                    'Add data',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                ),
              ),
            ],
          ),
        ),

        // Health & Status Ribbon
        if (workspace.connections.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: AppColors.of(context).border,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Wrap(
              spacing: Space.xl,
              runSpacing: Space.sm,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _RibbonItem(
                  icon: Icons.storage_rounded,
                  label: '${workspace.connections.length} Databases Connected',
                  color: Brand.orangeDeep,
                ),
                _RibbonItem(
                  icon: Icons.check_circle_rounded,
                  label: '${workspace.activeCount} Verified & Online',
                  color: const Color(0xFF10B981),
                ),
                const _RibbonItem(
                  icon: Icons.shield_rounded,
                  label: 'Strict Read-Only Execution',
                  color: Brand.amber,
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.lg),
        ],

        // Search & Filter Toolbar
        if (workspace.connections.isNotEmpty) ...[
          Container(
            decoration: BoxDecoration(
              color: AppColors.of(context).tint,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.of(context).border),
            ),
            child: TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Search connections by name, host, or database…',
                hintStyle: TextStyle(
                  fontSize: 13,
                  color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
                ),
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () => setState(_search.clear),
                      ),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              ),
            ),
          ),
          const SizedBox(height: Space.md),

          // Engine Filter Chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ChoiceChip(
                  label: Text('All (${workspace.connections.length})'),
                  selected: _type == null,
                  onSelected: (_) => setState(() => _type = null),
                ),
                const SizedBox(width: Space.sm),
                for (final type in DbType.values)
                  Padding(
                    padding: const EdgeInsets.only(right: Space.sm),
                    child: ChoiceChip(
                      avatar: Icon(type.icon, size: 16, color: type.brandColor),
                      label: Text(type.label),
                      selected: _type == type,
                      onSelected: (selected) =>
                          setState(() => _type = selected ? type : null),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: Space.xl),
        ],

        // Connections Grid Content
        _content(context, workspace, results),
      ],
    );
  }

  Widget _content(
    BuildContext context,
    Workspace workspace,
    List<DbConnection> results,
  ) {
    if (!workspace.loaded) {
      return const ResponsiveGrid(
        children: [
          SkeletonCard(height: 200),
          SkeletonCard(height: 200),
          SkeletonCard(height: 200),
        ],
      );
    }
    if (workspace.error != null && workspace.connections.isEmpty) {
      return ErrorState(message: workspace.error!, onRetry: workspace.refresh);
    }
    if (workspace.connections.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(Space.xxl),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: AppColors.of(context).border),
        ),
        child: Column(
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.storage_rounded,
                size: 34,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            const SizedBox(height: Space.lg),
            Text(
              'No database connections yet',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: Space.xs),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Text(
                'Connect MySQL, PostgreSQL, Microsoft SQL Server, or MongoDB. You can explore schemas and ask AI questions right away.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      height: 1.45,
                    ),
              ),
            ),
            const SizedBox(height: Space.lg),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final type in DbType.values)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: DbIcon(type, size: 32),
                  ),
              ],
            ),
            const SizedBox(height: Space.xl),
            AppButton(
              label: 'Add data',
              icon: Icons.add_rounded,
              onPressed: () => ConnectionActions.create(context),
            ),
          ],
        ),
      );
    }
    if (results.isEmpty) {
      return EmptyState(
        icon: Icons.search_off_rounded,
        title: 'No matching connections',
        message: 'Try adjusting your search query or clear the engine filter.',
        action: AppButton.secondary(
          label: 'Clear filters',
          onPressed: () => setState(() {
            _search.clear();
            _type = null;
          }),
        ),
      );
    }
    return ResponsiveGrid(
      children: [
        for (final connection in results)
          ConnectionActions.card(context, workspace, connection),
      ],
    );
  }
}

class _RibbonItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _RibbonItem({
    required this.icon,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }
}
