import 'package:flutter/material.dart';

import '../models/db_connection.dart';
import '../models/scheduled_report.dart';
import '../services/report_service.dart';
import '../state/workspace.dart';
import '../theme/app_theme.dart';
import '../utils/file_saver.dart';
import '../utils/formatters.dart';
import '../widgets/feedback.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  final _service = ReportService();
  List<ScheduledReport> _reports = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await _service.getReports();
      if (mounted) setState(() => _reports = list);
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not load scheduled reports.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggle(ScheduledReport report) async {
    try {
      final updated = await _service.toggleReport(report.id);
      setState(() {
        final idx = _reports.indexWhere((r) => r.id == report.id);
        if (idx >= 0) _reports[idx] = updated;
      });
      if (mounted) {
        showToast(context, updated.isEnabled ? 'Report schedule resumed' : 'Report paused');
      }
    } catch (e) {
      if (mounted) showToast(context, 'Failed to update report status', error: true);
    }
  }

  Future<void> _runNow(ScheduledReport report) async {
    showToast(context, 'Starting report execution…');
    try {
      await _service.runReport(report.id);
      await _load();
      if (mounted) showToast(context, 'Report generated successfully!');
    } catch (e) {
      if (mounted) showToast(context, 'Report execution failed: $e', error: true);
    }
  }

  Future<void> _delete(ScheduledReport report) async {
    final confirmed = await confirmDestructive(
      context,
      title: 'Delete Scheduled Report?',
      message: 'This will remove "${report.name}" and cancel its future runs.',
    );
    if (!confirmed) return;

    try {
      await _service.deleteReport(report.id);
      setState(() => _reports.removeWhere((r) => r.id == report.id));
      if (mounted) showToast(context, 'Report deleted');
    } catch (e) {
      if (mounted) showToast(context, 'Failed to delete report', error: true);
    }
  }

  void _showCreateDialog() {
    final ws = WorkspaceScope.read(context);
    if (!ws.connections.any((c) => c.canCreate)) {
      showToast(
        context,
        ws.connections.isEmpty
            ? 'Please connect a database first before creating a report.'
            : 'Viewers can\'t create reports on shared databases.',
        error: true,
      );
      return;
    }

    showDialog(
      context: context,
      builder: (ctx) => _CreateReportDialog(
        connections: ws.connections.where((c) => c.canCreate).toList(),
        onCreated: (newReport) {
          setState(() => _reports.insert(0, newReport));
          showToast(context, 'Scheduled report created successfully');
        },
      ),
    );
  }

  void _viewExecutions(ScheduledReport report) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.9,
        builder: (_, scroll) => _ExecutionsSheet(report: report, scrollController: scroll),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final app = AppColors.of(context);

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.all(Space.xl),
            children: [
              // Header
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      gradient: Brand.gradient,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(Icons.schedule_rounded, color: Colors.white, size: 24),
                  ),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Scheduled Reports', style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                        Text('Automate recurring data exports in CSV, JSON or Excel', style: TextStyle(color: app.muted, fontSize: 13)),
                      ],
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: _showCreateDialog,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('New Report'),
                  ),
                ],
              ),
              const SizedBox(height: Space.xl),

              if (_loading)
                const Center(child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator()))
              else if (_error != null)
                Center(
                  child: Column(
                    children: [
                      Text(_error!),
                      const SizedBox(height: Space.sm),
                      TextButton(onPressed: _load, child: const Text('Retry')),
                    ],
                  ),
                )
              else if (_reports.isEmpty)
                Container(
                  padding: const EdgeInsets.all(Space.xxl),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: app.border),
                  ),
                  child: Column(
                    children: [
                      Icon(Icons.event_note_rounded, size: 48, color: app.muted),
                      const SizedBox(height: Space.md),
                      const Text('No scheduled reports yet', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                      const SizedBox(height: Space.xs),
                      Text(
                        'Set up daily, weekly, or monthly database exports and access completed runs.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: app.muted, fontSize: 13),
                      ),
                      const SizedBox(height: Space.lg),
                      FilledButton.icon(
                        onPressed: _showCreateDialog,
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Create your first report'),
                      ),
                    ],
                  ),
                )
              else
                for (final r in _reports) ...[
                  _ReportCard(
                    report: r,
                    onToggle: () => _toggle(r),
                    onRunNow: () => _runNow(r),
                    onDelete: () => _delete(r),
                    onViewExecutions: () => _viewExecutions(r),
                  ),
                  const SizedBox(height: Space.md),
                ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ReportCard extends StatelessWidget {
  final ScheduledReport report;
  final VoidCallback onToggle;
  final VoidCallback onRunNow;
  final VoidCallback onDelete;
  final VoidCallback onViewExecutions;

  const _ReportCard({
    required this.report,
    required this.onToggle,
    required this.onRunNow,
    required this.onDelete,
    required this.onViewExecutions,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final app = AppColors.of(context);

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: app.border),
      ),
      padding: const EdgeInsets.all(Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: report.isEnabled
                      ? const Color(0xFF10B981).withValues(alpha: 0.12)
                      : Colors.grey.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  report.isEnabled ? 'ACTIVE' : 'PAUSED',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: report.isEnabled ? const Color(0xFF10B981) : app.muted,
                  ),
                ),
              ),
              const SizedBox(width: Space.sm),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  report.outputFormat.toUpperCase(),
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: theme.colorScheme.primary),
                ),
              ),
              const Spacer(),
              IconButton(
                icon: Icon(report.isEnabled ? Icons.pause_circle_outline_rounded : Icons.play_circle_outline_rounded),
                tooltip: report.isEnabled ? 'Pause report' : 'Resume report',
                onPressed: onToggle,
              ),
              IconButton(
                icon: const Icon(Icons.play_arrow_rounded, color: Brand.orangeDeep),
                tooltip: 'Run now',
                onPressed: onRunNow,
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent, size: 20),
                tooltip: 'Delete report',
                onPressed: onDelete,
              ),
            ],
          ),
          const SizedBox(height: Space.sm),
          Text(report.name, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: Space.md),
          Wrap(
            spacing: Space.md,
            runSpacing: Space.xs,
            children: [
              _MetaItem(
                icon: Icons.repeat_rounded,
                text: '${report.frequency.toUpperCase()} at ${report.executionTime} (${report.timezone})',
              ),
              if (report.connectionName.isNotEmpty)
                _MetaItem(icon: Icons.storage_rounded, text: report.connectionName),
              if (report.isEnabled && report.nextRunAt != null)
                _MetaItem(
                  icon: Icons.event_rounded,
                  text: 'Next run ${shortDate(report.nextRunAt!.toLocal())}, ${clockTime(report.nextRunAt!.toLocal())}',
                ),
            ],
          ),
          const SizedBox(height: Space.md),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(Space.sm),
            decoration: BoxDecoration(
              color: app.codeBackground,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              report.query,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: monoFont.copyWith(fontSize: 11),
            ),
          ),
          const SizedBox(height: Space.md),
          Row(
            children: [
              if (report.lastRunAt != null)
                Text(
                  'Last run: ${timeAgo(report.lastRunAt!)} (${report.lastRunStatus})',
                  style: TextStyle(fontSize: 11, color: app.muted),
                ),
              const Spacer(),
              TextButton.icon(
                onPressed: onViewExecutions,
                icon: const Icon(Icons.history_rounded, size: 16),
                label: const Text('View Executions & Download'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MetaItem extends StatelessWidget {
  final IconData icon;
  final String text;

  const _MetaItem({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final muted = AppColors.of(context).muted;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: muted),
        const SizedBox(width: 4),
        Flexible(
          child: Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: muted)),
        ),
      ],
    );
  }
}

class _CreateReportDialog extends StatefulWidget {
  final List<DbConnection> connections;
  final ValueChanged<ScheduledReport> onCreated;

  const _CreateReportDialog({required this.connections, required this.onCreated});

  @override
  State<_CreateReportDialog> createState() => _CreateReportDialogState();
}

class _CreateReportDialogState extends State<_CreateReportDialog> {
  final _service = ReportService();
  final _titleController = TextEditingController();
  final _promptController = TextEditingController();
  final _timeController = TextEditingController(text: '09:00');

  late String _selectedConnId = widget.connections.first.id;
  String _frequency = 'daily';
  String _format = 'pdf';
  bool _submitting = false;

  @override
  void dispose() {
    _titleController.dispose();
    _promptController.dispose();
    _timeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Create Scheduled Report'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _titleController,
              decoration: const InputDecoration(labelText: 'Report Title', hintText: 'e.g. Weekly Active Customers'),
            ),
            const SizedBox(height: Space.md),
            DropdownButtonFormField<String>(
              initialValue: _selectedConnId,
              decoration: const InputDecoration(labelText: 'Database Connection'),
              items: [
                for (final c in widget.connections)
                  DropdownMenuItem(value: c.id, child: Text('${c.name} (${c.dbType.label})')),
              ],
              onChanged: (v) => setState(() => _selectedConnId = v!),
            ),
            const SizedBox(height: Space.md),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _frequency,
                    decoration: const InputDecoration(labelText: 'Frequency'),
                    items: const [
                      DropdownMenuItem(value: 'daily', child: Text('Daily')),
                      DropdownMenuItem(value: 'weekly', child: Text('Weekly')),
                      DropdownMenuItem(value: 'monthly', child: Text('Monthly')),
                    ],
                    onChanged: (v) => setState(() => _frequency = v!),
                  ),
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _format,
                    decoration: const InputDecoration(labelText: 'Format'),
                    items: const [
                      DropdownMenuItem(value: 'pdf', child: Text('PDF')),
                      DropdownMenuItem(value: 'excel', child: Text('Excel (.xlsx)')),
                      DropdownMenuItem(value: 'csv', child: Text('CSV')),
                      DropdownMenuItem(value: 'json', child: Text('JSON')),
                    ],
                    onChanged: (v) => setState(() => _format = v!),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.md),
            TextField(
              controller: _timeController,
              keyboardType: TextInputType.datetime,
              decoration: const InputDecoration(
                labelText: 'Delivery Time (24-hour, HH:MM)',
                hintText: '09:00',
                helperText: "In your business's time zone",
              ),
            ),
            const SizedBox(height: Space.md),
            TextField(
              controller: _promptController,
              minLines: 3,
              maxLines: 6,
              decoration: const InputDecoration(
                labelText: 'Prompt',
                hintText: 'e.g. Weekly active customers or SQL / MongoDB query',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: _submitting
              ? null
              : () async {
                  final title = _titleController.text.trim();
                  final prompt = _promptController.text.trim();
                  if (title.isEmpty || prompt.isEmpty) {
                    showToast(context, 'Report title and prompt are required', error: true);
                    return;
                  }
                  setState(() => _submitting = true);
                  try {
                    final report = await _service.createReport({
                      'title': title,
                      'name': title,
                      'prompt': prompt,
                      'query': prompt,
                      'frequency': _frequency,
                      'delivery_time': _timeController.text.trim(),
                      'execution_time': _timeController.text.trim(),
                      'format': _format,
                      'output_format': _format,
                      'connection_id': _selectedConnId,
                    });
                    if (context.mounted) {
                      widget.onCreated(report);
                      Navigator.pop(context);
                    }
                  } catch (e) {
                    if (context.mounted) showToast(context, '$e', error: true);
                  } finally {
                    if (mounted) setState(() => _submitting = false);
                  }
                },
          child: const Text('Create Report'),
        ),
      ],
    );
  }
}

class _ExecutionsSheet extends StatefulWidget {
  final ScheduledReport report;
  final ScrollController scrollController;

  const _ExecutionsSheet({required this.report, required this.scrollController});

  @override
  State<_ExecutionsSheet> createState() => _ExecutionsSheetState();
}

class _ExecutionsSheetState extends State<_ExecutionsSheet> {
  final _service = ReportService();
  List<ReportExecutionItem> _executions = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await _service.getExecutions(widget.report.id);
      if (mounted) setState(() => _executions = list);
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _download(ReportExecutionItem ex) async {
    try {
      final bytes = await _service.downloadExecution(ex.id);
      final path = await saveFile(ex.fileName, bytes, 'application/octet-stream');
      if (mounted) showToast(context, path == null ? 'Report downloaded' : 'Saved to $path');
    } on SaveCancelled {
      // The user closed the save screen.
    } catch (e) {
      if (mounted) showToast(context, 'Download failed: $e', error: true);
    }
  }

  Future<void> _retry(ReportExecutionItem ex) async {
    showToast(context, 'Retrying execution…');
    try {
      await _service.retryExecution(ex.id);
      await _load();
      if (mounted) showToast(context, 'Retry succeeded');
    } catch (e) {
      if (mounted) showToast(context, 'Retry failed: $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final app = AppColors.of(context);

    return Padding(
      padding: const EdgeInsets.all(Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Execution History: ${widget.report.name}',
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: Space.md),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _executions.isEmpty
                    ? Center(
                        child: Text('No executions recorded yet. Tap "Run now" to generate one.', style: TextStyle(color: app.muted)),
                      )
                    : ListView.separated(
                        controller: widget.scrollController,
                        itemCount: _executions.length,
                        separatorBuilder: (_, _) => const SizedBox(height: Space.sm),
                        itemBuilder: (_, i) {
                          final ex = _executions[i];
                          final isOk = ex.status == 'completed';
                          return Container(
                            padding: const EdgeInsets.all(Space.md),
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.surface,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: app.border),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  isOk ? Icons.check_circle_rounded : Icons.error_rounded,
                                  color: isOk ? const Color(0xFF10B981) : theme.colorScheme.error,
                                ),
                                const SizedBox(width: Space.md),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        ex.fileName.isNotEmpty ? ex.fileName : 'Execution #${ex.id.substring(ex.id.length - 6)}',
                                        style: const TextStyle(fontWeight: FontWeight.w700),
                                      ),
                                      Text(
                                        '${timeAgo(ex.startedAt)} · ${ex.rowCount} rows · ${ex.durationMs}ms',
                                        style: TextStyle(fontSize: 12, color: app.muted),
                                      ),
                                      if (ex.errorMessage.isNotEmpty)
                                        Text(ex.errorMessage, style: TextStyle(fontSize: 11, color: theme.colorScheme.error)),
                                    ],
                                  ),
                                ),
                                if (isOk)
                                  IconButton(
                                    icon: const Icon(Icons.download_rounded),
                                    tooltip: 'Download report',
                                    onPressed: () => _download(ex),
                                  )
                                else
                                  IconButton(
                                    icon: const Icon(Icons.refresh_rounded),
                                    tooltip: 'Retry execution',
                                    onPressed: () => _retry(ex),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
