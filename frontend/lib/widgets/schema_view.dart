import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Expandable list of tables/collections with their columns or fields (metadata only).
class SchemaView extends StatelessWidget {
  final Map<String, dynamic> schema;

  const SchemaView({super.key, required this.schema});

  bool get _isMongo => schema.containsKey('collections');

  @override
  Widget build(BuildContext context) {
    final items = List<Map<String, dynamic>>.from((_isMongo ? schema['collections'] : schema['tables']) as List);
    if (items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(Space.md),
        child: Text(_isMongo ? 'No collections found.' : 'No tables found.'),
      );
    }
    return Column(
      children: [for (final item in items) _ItemTile(item: item, isMongo: _isMongo)],
    );
  }
}

class _ItemTile extends StatelessWidget {
  final Map<String, dynamic> item;
  final bool isMongo;

  const _ItemTile({required this.item, required this.isMongo});

  @override
  Widget build(BuildContext context) {
    final app = AppColors.of(context);
    final fields = (isMongo ? item['fields'] : item['columns']) as List;
    final foreignKeys = {
      for (final fk in (item['foreign_keys'] as List?) ?? []) fk['column'] as String: fk['references'] as String,
    };

    return ExpansionTile(
      shape: const Border(),
      tilePadding: const EdgeInsets.symmetric(horizontal: Space.sm),
      leading: Icon(isMongo ? Icons.folder_outlined : Icons.table_chart_outlined, size: 18, color: app.muted),
      title: Row(
        children: [
          Flexible(
            child: Text(item['name'] as String, style: monoFont.copyWith(fontSize: 13, fontWeight: FontWeight.w600)),
          ),
          if (item['selected'] == false) const _Tag('Not used'),
        ],
      ),
      subtitle: Text(
        '${fields.length} ${isMongo ? 'fields' : 'columns'}',
        style: TextStyle(fontSize: 12, color: app.muted),
      ),
      children: [
        for (final field in fields)
          Padding(
            padding: const EdgeInsets.fromLTRB(52, 4, Space.md, 4),
            child: Row(
              children: [
                Expanded(child: Text(field['name'] as String, style: monoFont.copyWith(fontSize: 12.5))),
                if (!isMongo && field['primary_key'] == true) const _Tag('PK'),
                if (foreignKeys[field['name']] case final ref?) _Tag('→ $ref'),
                const SizedBox(width: Space.sm),
                Flexible(
                  child: Text(
                    isMongo ? (field['types'] as List).join(' | ') : field['type'] as String,
                    style: TextStyle(fontSize: 12, color: app.muted),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: Space.sm),
      ],
    );
  }
}

class _Tag extends StatelessWidget {
  final String text;

  const _Tag(this.text);

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return Container(
      margin: const EdgeInsets.only(left: Space.xs),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(4)),
      child: Text(
        text,
        style: TextStyle(fontSize: 10.5, color: color, fontWeight: FontWeight.w600),
      ),
    );
  }
}
