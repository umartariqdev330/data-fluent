import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'skeleton.dart';

/// Dashboard summary metric. Shows a skeleton while [value] is null.
class StatCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final int? value;
  final String? caption;

  /// Shown instead of [value] for formatted numbers such as "1.2K" or "$0.04".
  final String? text;

  /// Accent for the icon tile; defaults to the brand orange.
  final Color? color;

  const StatCard({super.key, required this.icon, required this.label, this.value, this.caption, this.text, this.color});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final app = AppColors.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final accent = color ?? theme.colorScheme.primary;
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: Radii.large,
        border: Border.all(color: app.border),
        boxShadow: app.cardShadow,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Narrow cards (three across on a phone) use a smaller icon and drop the caption.
          final compact = constraints.maxWidth < 180;
          final tile = compact ? 30.0 : 40.0;
          return Padding(
            padding: EdgeInsets.all(compact ? Space.md : Space.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: tile,
                  height: tile,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(tile * 0.32),
                  ),
                  child: Icon(icon, size: tile * 0.52, color: accent),
                ),
                SizedBox(height: compact ? Space.sm : Space.md),
                value == null && text == null
                    ? const Skeleton(width: 40, height: 26)
                    : Text(
                        text ?? '$value',
                        style: (compact ? theme.textTheme.titleLarge : theme.textTheme.headlineMedium)?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: (compact ? theme.textTheme.bodySmall : theme.textTheme.bodyMedium)?.copyWith(
                    color: muted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (caption != null && !compact) ...[
                  const SizedBox(height: Space.xs),
                  Text(caption!, style: theme.textTheme.bodySmall?.copyWith(color: muted)),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}
