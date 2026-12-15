import 'package:flutter/material.dart';

import '../services/api_client.dart';
import '../services/connection_service.dart';
import '../state/workspace.dart';
import '../theme/app_theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_logo.dart';
import '../widgets/feedback.dart';
import '../widgets/skeleton.dart';
import 'app_shell.dart';

/// Lets the user choose which tables/collections the app may use for a connection,
/// and provide descriptions for tables/collections and individual fields/columns
/// to guide the AI model in choosing the right columns and generating accurate queries.
class TableSelectionScreen extends StatefulWidget {
  final String connectionId;

  /// Shown right after a new connection is saved: offers "use all tables" as a skip.
  final bool afterCreate;

  const TableSelectionScreen({super.key, required this.connectionId, this.afterCreate = false});

  @override
  State<TableSelectionScreen> createState() => _TableSelectionScreenState();
}

class _TableSelectionScreenState extends State<TableSelectionScreen> {
  final _service = ConnectionService();
  final _search = TextEditingController();

  List<Map<String, dynamic>> _items = [];
  final Set<String> _selected = {};
  final Map<String, TextEditingController> _tableDescControllers = {};
  final Map<String, Map<String, TextEditingController>> _colDescControllers = {};

  bool _isMongo = false;
  int _total = 0;

  /// Saved descriptions as loaded, so tables not in this list (beyond the read limit) keep theirs.
  Map<String, dynamic> _savedTableDescriptions = {};
  Map<String, dynamic> _savedColumnDescriptions = {};
  bool _loading = true;
  bool _saving = false;
  String? _error;

  String get _noun => _isMongo ? 'collection' : 'table';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    _disposeDescControllers();
    super.dispose();
  }

  void _disposeDescControllers() {
    for (final c in _tableDescControllers.values) {
      c.dispose();
    }
    _tableDescControllers.clear();
    for (final m in _colDescControllers.values) {
      for (final c in m.values) {
        c.dispose();
      }
    }
    _colDescControllers.clear();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final schema = await _service.schema(widget.connectionId);
      _isMongo = schema.containsKey('collections');
      _items = List<Map<String, dynamic>>.from((schema[_isMongo ? 'collections' : 'tables'] as List?) ?? const []);
      _savedTableDescriptions = Map<String, dynamic>.from((schema['table_descriptions'] as Map?) ?? const {});
      _savedColumnDescriptions = Map<String, dynamic>.from((schema['column_descriptions'] as Map?) ?? const {});

      _disposeDescControllers();

      _selected
        ..clear()
        ..addAll([
          for (final item in _items)
            if (item['selected'] != false) item['name'] as String,
        ]);

      for (final item in _items) {
        final name = item['name'] as String;
        _tableDescControllers[name] = TextEditingController(text: (item['description'] as String?) ?? '');

        final fields = List<Map<String, dynamic>>.from((item[_isMongo ? 'fields' : 'columns'] as List?) ?? const []);
        final colMap = <String, TextEditingController>{};
        for (final f in fields) {
          final fName = f['name'] as String;
          colMap[fName] = TextEditingController(text: (f['description'] as String?) ?? '');
        }
        _colDescControllers[name] = colMap;
      }

      _total = (schema['total_items'] as int?) ?? _items.length;
    } on ApiException catch (e) {
      _error = e.message;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    if (_selected.isEmpty) {
      showToast(context, 'Select at least one $_noun.', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      // Everything selected is stored as "all", so tables added later are included too.
      final all = _selected.length == _items.length;
      final tables = all
          ? <String>[]
          : [
              for (final item in _items)
                if (_selected.contains(item['name'])) item['name'] as String,
            ];

      // Start from what was saved for tables not shown here, then apply this screen's edits.
      final tableDescriptions = <String, String>{
        for (final entry in _savedTableDescriptions.entries)
          if (!_tableDescControllers.containsKey(entry.key)) entry.key: '${entry.value}',
      };
      for (final entry in _tableDescControllers.entries) {
        final val = entry.value.text.trim();
        if (val.isNotEmpty) {
          tableDescriptions[entry.key] = val;
        }
      }

      final columnDescriptions = <String, Map<String, String>>{
        for (final entry in _savedColumnDescriptions.entries)
          if (!_colDescControllers.containsKey(entry.key) && entry.value is Map)
            entry.key: {for (final c in (entry.value as Map).entries) '${c.key}': '${c.value}'},
      };
      for (final tableEntry in _colDescControllers.entries) {
        final fields = <String, String>{};
        for (final fieldEntry in tableEntry.value.entries) {
          final val = fieldEntry.value.text.trim();
          if (val.isNotEmpty) {
            fields[fieldEntry.key] = val;
          }
        }
        if (fields.isNotEmpty) {
          columnDescriptions[tableEntry.key] = fields;
        }
      }

      final updated = await _service.updateTables(
        widget.connectionId,
        tables,
        tableDescriptions: tableDescriptions,
        columnDescriptions: columnDescriptions,
      );
      if (!mounted) return;
      WorkspaceScope.read(context).upsertConnection(updated);
      AppShell.of(context).chat.refreshSchema(widget.connectionId);
      showToast(
        context,
        all ? '$appName can use all ${_noun}s' : '$appName will use ${_selected.length} of ${_items.length} ${_noun}s',
      );
      Navigator.pop(context);
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _setAll(bool value, List<Map<String, dynamic>> items) => setState(() {
    for (final item in items) {
      value ? _selected.add(item['name'] as String) : _selected.remove(item['name']);
    }
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.afterCreate ? 'Choose what $appName can use' : 'Tables & Fields used by $appName')),
      body: _loading
          ? const Padding(
              padding: EdgeInsets.all(Space.xl),
              child: Column(
                children: [
                  SkeletonCard(),
                  SizedBox(height: Space.md),
                  SkeletonCard(),
                ],
              ),
            )
          : _error != null
          ? ErrorState(message: _error!, onRetry: _load)
          : _content(context),
      bottomNavigationBar: _footer(context),
    );
  }

  Widget _content(BuildContext context) {
    final theme = Theme.of(context);
    final query = _search.text.trim().toLowerCase();
    final visible = _items.where((item) {
      final name = (item['name'] as String).toLowerCase();
      if (name.contains(query)) return true;
      final fields = (item[_isMongo ? 'fields' : 'columns'] as List?) ?? const [];
      return fields.any((f) => (f['name'] as String).toLowerCase().contains(query));
    }).toList();

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780),
        child: ListView(
          padding: const EdgeInsets.all(Space.lg),
          children: [
            Text(
              'Select the ${_noun}s $appName may use. You can also provide descriptions for ${_noun}s and individual fields '
              'to help the AI accurately choose columns and generate optimal queries.',
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: Space.md),
            TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Search ${_noun}s and fields',
                prefixIcon: const Icon(Icons.search, size: 20),
              ),
            ),
            const SizedBox(height: Space.sm),
            Row(
              children: [
                Expanded(
                  child: Text('${_selected.length} of ${_items.length} selected', style: theme.textTheme.labelLarge),
                ),
                TextButton(onPressed: () => _setAll(true, visible), child: const Text('Select all')),
                TextButton(onPressed: () => _setAll(false, visible), child: const Text('Clear')),
              ],
            ),
            if (_total > _items.length)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.sm),
                child: StatusBanner(
                  'This database has $_total ${_noun}s; $appName lists the first ${_items.length}. '
                  'The others can\'t be used in questions.',
                  tone: BannerTone.info,
                ),
              ),
            if (_items.isEmpty)
              EmptyState(
                icon: Icons.table_chart_outlined,
                title: 'No ${_noun}s found',
                message: 'This database has no readable ${_noun}s.',
              )
            else
              Card(
                child: Column(
                  children: [
                    for (int i = 0; i < visible.length; i++) ...[
                      if (i > 0) const Divider(height: 1),
                      _TableTile(
                        item: visible[i],
                        isMongo: _isMongo,
                        selected: _selected.contains(visible[i]['name']),
                        tableDescController: _tableDescControllers[visible[i]['name']],
                        colDescControllers: _colDescControllers[visible[i]['name']] ?? const {},
                        onChanged: (value) => setState(
                          () => value ? _selected.add(visible[i]['name'] as String) : _selected.remove(visible[i]['name']),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget? _footer(BuildContext context) {
    if (_loading) return null;
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border(top: BorderSide(color: AppColors.of(context).border)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            AppButton.secondary(
              label: widget.afterCreate ? 'Use all for now' : 'Cancel',
              onPressed: _saving ? null : () => Navigator.pop(context),
            ),
            const Spacer(),
            if (_error == null)
              AppButton(
                label: 'Save (${_selected.length})',
                icon: Icons.check,
                loading: _saving,
                onPressed: _selected.isEmpty ? null : _save,
              ),
          ],
        ),
      ),
    );
  }
}

class _TableTile extends StatelessWidget {
  final Map<String, dynamic> item;
  final bool isMongo;
  final bool selected;
  final TextEditingController? tableDescController;
  final Map<String, TextEditingController> colDescControllers;
  final ValueChanged<bool> onChanged;

  const _TableTile({
    required this.item,
    required this.isMongo,
    required this.selected,
    this.tableDescController,
    this.colDescControllers = const {},
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = AppColors.of(context).muted;
    final tableName = item['name'] as String;
    final fields = List<Map<String, dynamic>>.from((item[isMongo ? 'fields' : 'columns'] as List?) ?? const []);

    return ExpansionTile(
      shape: const Border(),
      collapsedShape: const Border(),
      leading: Semantics(
        label: 'Use $tableName',
        child: Checkbox(value: selected, onChanged: (value) => onChanged(value ?? false)),
      ),
      title: Row(
        children: [
          Expanded(
            child: Text(tableName, style: monoFont.copyWith(fontSize: 13.5, fontWeight: FontWeight.w600)),
          ),
          if (tableDescController != null && tableDescController!.text.trim().isNotEmpty)
            Tooltip(
              message: tableDescController!.text.trim(),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                margin: const EdgeInsets.only(right: 6),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.notes, size: 12, color: theme.colorScheme.primary),
                    const SizedBox(width: 4),
                    Text('Has notes', style: TextStyle(fontSize: 10.5, color: theme.colorScheme.primary)),
                  ],
                ),
              ),
            ),
        ],
      ),
      subtitle: Text(
        '${fields.length} ${isMongo ? 'fields' : 'columns'}',
        style: TextStyle(fontSize: 12, color: muted),
      ),
      childrenPadding: const EdgeInsets.fromLTRB(48, 0, Space.lg, Space.md),
      children: [
        // Table/Collection level description box
        Container(
          margin: const EdgeInsets.only(bottom: Space.md),
          padding: const EdgeInsets.all(Space.sm),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.of(context).border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.auto_awesome, size: 14, color: theme.colorScheme.primary),
                  const SizedBox(width: 6),
                  Text(
                    '${isMongo ? 'Collection' : 'Table'} Description for AI',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: theme.colorScheme.primary),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Help the AI understand what this $tableName represents and what business data it contains.',
                style: TextStyle(fontSize: 11, color: muted),
              ),
              const SizedBox(height: 6),
              if (tableDescController != null)
                TextField(
                  controller: tableDescController,
                  style: const TextStyle(fontSize: 12.5),
                  maxLines: 2,
                  minLines: 1,
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'e.g. Stores ${isMongo ? 'collection' : 'table'} records, categories, orders or customer profiles...',
                    hintStyle: TextStyle(fontSize: 11.5, color: muted.withValues(alpha: 0.7)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
                    filled: true,
                    fillColor: theme.colorScheme.surface,
                  ),
                ),
            ],
          ),
        ),

        // Section header for columns / fields
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              Text(
                '${isMongo ? 'FIELDS' : 'COLUMNS'} & DESCRIPTIONS',
                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 0.8, color: muted),
              ),
              const Spacer(),
              Text(
                'Help AI pick right columns',
                style: TextStyle(fontSize: 10.5, color: muted.withValues(alpha: 0.8)),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        const SizedBox(height: 8),

        // Fields list with independent description input for each field
        for (final field in fields) ...[
          _FieldRow(
            fieldName: field['name'] as String,
            fieldType: isMongo
                ? (field['types'] as List).join(' | ')
                : field['type'] as String,
            controller: colDescControllers[field['name']],
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _FieldRow extends StatelessWidget {
  final String fieldName;
  final String fieldType;
  final TextEditingController? controller;

  const _FieldRow({
    required this.fieldName,
    required this.fieldType,
    this.controller,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = AppColors.of(context).muted;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.of(context).border.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  fieldName,
                  style: monoFont.copyWith(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  fieldType,
                  style: TextStyle(fontSize: 11, color: muted, fontFamily: monoFont.fontFamily),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          if (controller != null)
            TextField(
              controller: controller,
              style: const TextStyle(fontSize: 12),
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Description for "$fieldName" (optional, e.g. primary key, slug, name...)',
                hintStyle: TextStyle(fontSize: 11, color: muted.withValues(alpha: 0.7)),
                prefixIcon: Icon(Icons.edit_note, size: 15, color: muted),
                prefixIconConstraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(5),
                  borderSide: BorderSide(color: AppColors.of(context).border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(5),
                  borderSide: BorderSide(color: AppColors.of(context).border.withValues(alpha: 0.5)),
                ),
                filled: true,
                fillColor: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.2),
              ),
            ),
        ],
      ),
    );
  }
}
