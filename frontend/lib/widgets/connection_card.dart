import 'package:flutter/material.dart';

import '../models/db_connection.dart';
import '../theme/app_theme.dart';
import '../theme/db_visuals.dart';
import '../utils/formatters.dart';
import 'db_widgets.dart';

/// Summary of a saved connection. Never shows credentials.
class ConnectionCard extends StatelessWidget {
  final DbConnection connection;
  final DateTime? lastUsed;
  final bool testing;
  final VoidCallback onOpen;
  final VoidCallback onChat;
  final VoidCallback onTest;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  const ConnectionCard({
    super.key,
    required this.connection,
    required this.lastUsed,
    required this.testing,
    required this.onOpen,
    required this.onChat,
    required this.onTest,
    this.onEdit,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final app = AppColors.of(context);

    final brandColor = connection.dbType.brandColor;
    final (dotColor, statusLabel) = switch ((testing, connection.lastTestOk)) {
      (true, _) => (primary, 'Testing connectionâ€¦'),
      (_, true) => (const Color(0xFF10B981), 'Connected & Verified'),
      (_, false) => (theme.colorScheme.error, 'Connection Failed'),
      _ => (AppColors.of(context).muted, 'Not tested yet'),
    };

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: brandColor.withValues(alpha: isDark ? 0.35 : 0.22),
          width: 1.3,
        ),
        boxShadow: [
          BoxShadow(
            color: brandColor.withValues(alpha: isDark ? 0.14 : 0.04),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(Space.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Row: Engine Icon + Name + Engine Tag + Menu
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      DbIcon(connection.dbType, size: 44),
                      Positioned(
                        right: -2,
                        top: -2,
                        child: Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            color: dotColor,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Theme.of(context).colorScheme.surface,
                              width: 2,
                            ),
                          ),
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
                          connection.name,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.2,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 3),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: brandColor.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                connection.dbType.fullName,
                                style: TextStyle(
                                  color: brandColor,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 10,
                                ),
                              ),
                            ),
                            if (connection.isShared)
                              Tooltip(
                                message: 'Shared by ${connection.ownerName}',
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: primary.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    'Shared · ${connection.accessRole}',
                                    style: TextStyle(color: primary, fontWeight: FontWeight.w700, fontSize: 10),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  _menu(context),
                ],
              ),

              const SizedBox(height: Space.md + 2),

              // Server Address Pill
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.of(context).codeBackground,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: app.border.withValues(alpha: 0.6),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(Icons.dns_outlined, size: 13, color: app.muted),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        connection.address,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: Space.sm + 2),

              // Table access & Status Row
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: primary.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.table_chart_outlined, size: 12, color: primary),
                        const SizedBox(width: 4),
                        Text(
                          connection.usesAllTables
                              ? 'All tables'
                              : '${connection.allowedTables.length} tables selected',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  Text(
                    statusLabel,
                    style: TextStyle(
                      color: dotColor,
                      fontWeight: FontWeight.w600,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 6),

              // Last Used Info
              if (lastUsed != null || connection.lastTestedAt != null)
                Text(
                  lastUsed != null
                      ? 'Last queried ${timeAgo(lastUsed!)}'
                      : 'Checked ${timeAgo(connection.lastTestedAt!)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: app.muted,
                    fontSize: 11,
                  ),
                ),

              const SizedBox(height: Space.md),
              const Divider(height: 1),
              const SizedBox(height: Space.sm),

              // Action Buttons
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: onChat,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      icon: const Icon(Icons.auto_awesome_rounded, size: 15),
                      label: const Text(
                        'Ask AI',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                  OutlinedButton.icon(
                    onPressed: onOpen,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const Icon(Icons.schema_rounded, size: 14),
                    label: const Text(
                      'Schema',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(width: Space.xs),
                  IconButton.outlined(
                    tooltip: 'Test latency',
                    onPressed: testing ? null : onTest,
                    icon: testing
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.speed_rounded, size: 16),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _menu(BuildContext context) {
    return PopupMenuButton<VoidCallback>(
      tooltip: 'More actions',
      icon: const Icon(Icons.more_vert_rounded, size: 20),
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        PopupMenuItem(
          value: onOpen,
          child: const _MenuRow(Icons.info_outline_rounded, 'Details & Tables'),
        ),
        if (onEdit != null)
          PopupMenuItem(
            value: onEdit,
            child: _MenuRow(
              Icons.edit_outlined,
              connection.dbType == DbType.file ? 'Rename' : 'Edit Connection',
            ),
          ),
        PopupMenuItem(
          value: onTest,
          child: const _MenuRow(Icons.speed_rounded, 'Test Connection'),
        ),
        if (onDelete != null)
          PopupMenuItem(
            value: onDelete,
            child: _MenuRow(
              Icons.delete_outline_rounded,
              'Delete',
              color: Theme.of(context).colorScheme.error,
            ),
          ),
      ],
    );
  }
}

class _MenuRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? color;

  const _MenuRow(this.icon, this.label, {this.color});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: Space.md),
        Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w500)),
      ],
    );
  }
}
