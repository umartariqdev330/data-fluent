import 'package:flutter/material.dart';

import '../models/db_connection.dart';
import '../theme/app_theme.dart';
import '../theme/db_visuals.dart';

/// Rounded tile with the engine's icon in its brand colour.
class DbIcon extends StatelessWidget {
  final DbType type;
  final double size;

  const DbIcon(this.type, {super.key, this.size = 40});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: type.fullName,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: type.brandColor.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(size / 4),
        ),
        child: Icon(type.icon, color: type.brandColor, size: size * 0.55),
      ),
    );
  }
}

/// Pill showing the last connection test outcome.
class StatusIndicator extends StatelessWidget {
  final bool? ok;
  final bool testing;

  const StatusIndicator({super.key, required this.ok, this.testing = false});

  @override
  Widget build(BuildContext context) {
    final app = AppColors.of(context);
    final (color, label) = switch ((testing, ok)) {
      (true, _) => (Theme.of(context).colorScheme.primary, 'Testing…'),
      (_, true) => (app.success, 'Connected'),
      (_, false) => (Theme.of(context).colorScheme.error, 'Failed'),
      _ => (app.muted, 'Not tested'),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (testing)
            SizedBox(width: 8, height: 8, child: CircularProgressIndicator(strokeWidth: 1.5, color: color))
          else
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: color),
          ),
        ],
      ),
    );
  }
}

/// Selectable card used to choose a database engine.
class DbSelectCard extends StatelessWidget {
  final DbType type;
  final bool selected;
  final VoidCallback onTap;

  const DbSelectCard({super.key, required this.type, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? primary.withValues(alpha: 0.05) : theme.colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: Radii.medium,
          side: BorderSide(color: selected ? primary : AppColors.of(context).border, width: selected ? 1.5 : 1),
        ),
        child: InkWell(
          borderRadius: Radii.medium,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(Space.lg),
            child: Row(
              children: [
                ExcludeSemantics(child: DbIcon(type, size: 44)),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(type.fullName, style: theme.textTheme.titleSmall),
                      const SizedBox(height: 2),
                      Text(
                        type.description,
                        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                AnimatedOpacity(
                  opacity: selected ? 1 : 0,
                  duration: const Duration(milliseconds: 150),
                  child: Icon(Icons.check_circle, color: primary, size: 20),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
