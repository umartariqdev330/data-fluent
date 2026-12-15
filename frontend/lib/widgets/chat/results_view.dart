import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/chat_message.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';
import '../feedback.dart';

enum _View { table, json }

/// Query results as a paginated table or a JSON document view, with copy actions.
class ResultsView extends StatefulWidget {
  final QueryResult result;
  final bool preferJson;

  /// Shown at the bottom of the card (e.g. the Excel export button).
  final Widget? footer;

  const ResultsView({super.key, required this.result, this.preferJson = false, this.footer});

  @override
  State<ResultsView> createState() => _ResultsViewState();
}

class _ResultsViewState extends State<ResultsView> {
  static const _pageSize = 25;
  late _View _view = widget.preferJson ? _View.json : _View.table;
  int _page = 0;

  QueryResult get _result => widget.result;
  int get _pageCount => (_result.rows.length / _pageSize).ceil();

  void _copy(String text, String what) {
    Clipboard.setData(ClipboardData(text: text));
    showToast(context, '$what copied to clipboard');
  }

  String _csv() {
    String cell(dynamic v) {
      final text = v == null ? '' : (v is Map || v is List ? jsonEncode(v) : '$v');
      return RegExp(r'[",\n]').hasMatch(text) ? '"${text.replaceAll('"', '""')}"' : text;
    }

    return [_result.columns.map(cell).join(','), for (final row in _result.rows) row.map(cell).join(',')].join('\n');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final app = AppColors.of(context);

    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border.all(color: app.border),
        borderRadius: Radii.large,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _toolbar(theme, app),
          const SizedBox(height: Space.md),
          if (_result.rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.lg),
              child: Row(
                children: [
                  Icon(Icons.inbox_outlined, size: 18, color: app.muted),
                  const SizedBox(width: Space.sm),
                  const Expanded(child: Text('No records found for this query.')),
                ],
              ),
            )
          else
            ClipRRect(
              borderRadius: Radii.medium,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 420),
                child: _view == _View.table ? _table(theme, app) : _json(theme, app),
              ),
            ),
          if (_view == _View.table && _pageCount > 1) _pager(theme),
          if (widget.footer != null) ...[const SizedBox(height: Space.md), widget.footer!],
        ],
      ),
    );
  }

  Widget _toolbar(ThemeData theme, AppColors app) {
    return Padding(
      padding: EdgeInsets.zero,
      child: Row(
        children: [
          Icon(Icons.table_chart_rounded, color: theme.colorScheme.primary, size: 22),
          const SizedBox(width: Space.sm),
          Text('Query result', style: theme.textTheme.titleMedium),
          const SizedBox(width: Space.sm),
          CountChip(plural(_result.rowCount, 'row')),
          if (_result.truncated) ...[
            const SizedBox(width: Space.sm),
            Tooltip(
              message: 'Results are capped by the server. Refine the question to narrow them down.',
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: app.warning.withValues(alpha: 0.12), borderRadius: Radii.small),
                child: Text(
                  'Limited',
                  style: TextStyle(fontSize: 11, color: app.warning, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
          const Spacer(),
          if (_result.rows.isNotEmpty) _ViewToggle(value: _view, onChanged: (v) => setState(() => _view = v)),
          PopupMenuButton<String>(
            tooltip: 'Copy results',
            icon: const Icon(Icons.copy_rounded, size: 18),
            onSelected: (format) => format == 'csv'
                ? _copy(_csv(), 'CSV')
                : _copy(const JsonEncoder.withIndent('  ').convert(_result.toRecords()), 'JSON'),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'csv', child: Text('Copy as CSV')),
              PopupMenuItem(value: 'json', child: Text('Copy as JSON')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _table(ThemeData theme, AppColors app) {
    final start = _page * _pageSize;
    final rows = _result.rows.skip(start).take(_pageSize).toList();
    final headerStyle = theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600, color: app.muted);

    return LayoutBuilder(
      builder: (context, constraints) => Scrollbar(
        child: SingleChildScrollView(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            // At least as wide as the panel; wider tables scroll horizontally.
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: constraints.maxWidth),
              child: DataTable(
                headingRowHeight: 38,
                dataRowMinHeight: 36,
                dataRowMaxHeight: 52,
                horizontalMargin: Space.md,
                columnSpacing: Space.xl,
                dividerThickness: 0.5,
                headingRowColor: WidgetStatePropertyAll(app.codeBackground),
                columns: [
                  DataColumn(label: Text('#', style: headerStyle), numeric: true),
                  for (final column in _result.columns) DataColumn(label: Text(column, style: headerStyle)),
                ],
                rows: [
                  for (var i = 0; i < rows.length; i++)
                    DataRow(
                      color: WidgetStatePropertyAll(i.isOdd ? app.codeBackground.withValues(alpha: 0.5) : null),
                      cells: [
                        DataCell(Text('${start + i + 1}', style: TextStyle(color: app.muted, fontSize: 12))),
                        for (final value in rows[i]) DataCell(_Cell(value)),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _json(ThemeData theme, AppColors app) {
    final text = const JsonEncoder.withIndent('  ').convert(_result.toRecords());
    return Container(
      color: app.codeBackground,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Space.md),
        child: SelectableText(text, style: monoFont.copyWith(fontSize: 12.5, height: 1.5)),
      ),
    );
  }

  Widget _pager(ThemeData theme) {
    final start = _page * _pageSize + 1;
    final end = ((_page + 1) * _pageSize).clamp(0, _result.rows.length);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 2),
      child: Row(
        children: [
          Text('$start–$end of ${_result.rows.length}', style: theme.textTheme.bodySmall),
          const Spacer(),
          IconButton(
            tooltip: 'Previous page',
            icon: const Icon(Icons.chevron_left),
            onPressed: _page > 0 ? () => setState(() => _page--) : null,
          ),
          IconButton(
            tooltip: 'Next page',
            icon: const Icon(Icons.chevron_right),
            onPressed: _page < _pageCount - 1 ? () => setState(() => _page++) : null,
          ),
        ],
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  final dynamic value;

  const _Cell(this.value);

  @override
  Widget build(BuildContext context) {
    final muted = AppColors.of(context).muted;
    final (text, style) = switch (value) {
      null => ('NULL', TextStyle(color: muted, fontStyle: FontStyle.italic, fontSize: 12)),
      Map() || List() => (jsonEncode(value), monoFont.copyWith(fontSize: 12)),
      num() => ('$value', monoFont.copyWith(fontSize: 13)),
      _ => ('$value', const TextStyle(fontSize: 13)),
    };
    final label = Text(text, style: style, overflow: TextOverflow.ellipsis, maxLines: 2);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 280),
      // Long values are truncated in the cell; the full value is available on hover.
      child: text.length > 40 ? Tooltip(message: text, child: label) : label,
    );
  }
}

class _ViewToggle extends StatelessWidget {
  final _View value;
  final ValueChanged<_View> onChanged;

  const _ViewToggle({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<_View>(
      segments: const [
        ButtonSegment(value: _View.table, icon: Icon(Icons.table_rows_outlined, size: 16), tooltip: 'Table view'),
        ButtonSegment(value: _View.json, icon: Icon(Icons.data_object, size: 16), tooltip: 'JSON view'),
      ],
      selected: {value},
      showSelectedIcon: false,
      style: const ButtonStyle(
        visualDensity: VisualDensity(horizontal: -3, vertical: -3),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      onSelectionChanged: (selection) => onChanged(selection.first),
    );
  }
}

/// Small grey pill with a count, e.g. "5 rows" or "3".
class CountChip extends StatelessWidget {
  final String text;

  const CountChip(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: AppColors.of(context).codeBackground, borderRadius: Radii.small),
      child: Text(
        text,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.of(context).muted),
      ),
    );
  }
}
