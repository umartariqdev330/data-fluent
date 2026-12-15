import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/chat_message.dart';
import '../../services/api_client.dart';
import '../../services/report_service.dart';
import '../../services/workspace_services.dart';
import '../../theme/app_theme.dart';
import '../feedback.dart';

/// Dialogs for reusing a chat answer: pin, schedule, alert, share, save query and feedback.

Future<void> showPinDialog(BuildContext context, ChatMessage message, String question) async {
  final title = TextEditingController(text: _shorten(question));
  var chartIndex = 0;
  final pinned = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const _DialogTitle(Icons.push_pin_outlined, 'Pin to dashboard'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(controller: title, decoration: const InputDecoration(labelText: 'Title')),
              if (message.visuals.length > 1) ...[
                const SizedBox(height: Space.md),
                DropdownButtonFormField<int>(
                  initialValue: chartIndex,
                  decoration: const InputDecoration(labelText: 'Chart'),
                  items: [
                    for (var i = 0; i < message.visuals.length; i++)
                      DropdownMenuItem(value: i, child: Text(message.visuals[i].title, overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (v) => setState(() => chartIndex = v ?? 0),
                ),
              ],
              const SizedBox(height: Space.md),
              const _Hint('The chart refreshes with live data every time you open the dashboard.'),
            ],
          ),
        ),
        actions: _actions(context, 'Pin'),
      ),
    ),
  );
  if (pinned != true || !context.mounted) return;
  await _run(context, 'Pinned to your dashboard', () {
    return PinService().pin(message.id, chartIndex: chartIndex, title: title.text.trim());
  });
}

Future<void> showScheduleDialog(BuildContext context, ChatMessage message, String question, [String? email]) async {
  final name = TextEditingController(text: _shorten(question));
  final time = TextEditingController(text: '09:00');
  var frequency = 'daily';
  var format = 'pdf';
  final saved = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const _DialogTitle(Icons.schedule_rounded, 'Schedule this report'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(controller: name, decoration: const InputDecoration(labelText: 'Report Title')),
                const SizedBox(height: Space.md),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: frequency,
                        decoration: const InputDecoration(labelText: 'Frequency'),
                        items: const [
                          DropdownMenuItem(value: 'daily', child: Text('Daily')),
                          DropdownMenuItem(value: 'weekly', child: Text('Weekly')),
                          DropdownMenuItem(value: 'monthly', child: Text('Monthly')),
                        ],
                        onChanged: (v) => setState(() => frequency = v ?? 'daily'),
                      ),
                    ),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: TextField(
                        controller: time,
                        keyboardType: TextInputType.datetime,
                        decoration: const InputDecoration(labelText: 'Delivery Time (HH:MM)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Space.md),
                DropdownButtonFormField<String>(
                  initialValue: format,
                  decoration: const InputDecoration(labelText: 'Format'),
                  items: const [
                    DropdownMenuItem(value: 'pdf', child: Text('PDF (branded)')),
                    DropdownMenuItem(value: 'excel', child: Text('Excel (branded, with charts)')),
                    DropdownMenuItem(value: 'csv', child: Text('CSV')),
                    DropdownMenuItem(value: 'json', child: Text('JSON')),
                  ],
                  onChanged: (v) => setState(() => format = v ?? 'pdf'),
                ),
                const SizedBox(height: Space.md),
                const _Hint("It re-runs this answer's query and you get a notification each time."),
              ],
            ),
          ),
        ),
        actions: _actions(context, 'Schedule'),
      ),
    ),
  );
  if (saved != true || !context.mounted) return;
  await _run(context, 'Report scheduled. Find it under Reports.', () {
    return ReportService().fromAnswer(message.id, {
      'title': name.text.trim().isEmpty ? 'Scheduled report' : name.text.trim(),
      'name': name.text.trim().isEmpty ? 'Scheduled report' : name.text.trim(),
      'frequency': frequency,
      'delivery_time': time.text.trim(),
      'execution_time': time.text.trim(),
      'format': format,
      'output_format': format,
    });
  });
}

Future<void> showShareDialog(BuildContext context, ChatMessage message) async {
  var format = 'pdf';
  var days = 7;
  final create = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const _DialogTitle(Icons.ios_share_rounded, 'Share a link'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'pdf', label: Text('PDF'), icon: Icon(Icons.picture_as_pdf_outlined)),
                  ButtonSegment(value: 'excel', label: Text('Excel'), icon: Icon(Icons.grid_on_rounded)),
                ],
                selected: {format},
                onSelectionChanged: (s) => setState(() => format = s.first),
              ),
              const SizedBox(height: Space.md),
              DropdownButtonFormField<int>(
                initialValue: days,
                decoration: const InputDecoration(labelText: 'Link works for'),
                items: const [
                  DropdownMenuItem(value: 1, child: Text('1 day')),
                  DropdownMenuItem(value: 7, child: Text('7 days')),
                  DropdownMenuItem(value: 30, child: Text('30 days')),
                ],
                onChanged: (v) => setState(() => days = v ?? 7),
              ),
              const SizedBox(height: Space.md),
              const _Hint(
                'Anyone with the link can download this report (with its data) until it expires. '
                'You can revoke links in Settings > Shared links.',
              ),
            ],
          ),
        ),
        actions: _actions(context, 'Create link'),
      ),
    ),
  );
  if (create != true || !context.mounted) return;
  try {
    final link = await ShareService().create(message.id, format: format, days: days);
    if (!context.mounted) return;
    await Clipboard.setData(ClipboardData(text: link.url));
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const _DialogTitle(Icons.link_rounded, 'Link copied'),
        content: SizedBox(width: 420, child: SelectableText(link.url, style: monoFont.copyWith(fontSize: 12))),
        actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done'))],
      ),
    );
  } on ApiException catch (e) {
    if (context.mounted) showToast(context, e.message, error: true);
  }
}

/// Optional comment for a 👎 rating. Returns null when cancelled.
Future<String?> askFeedbackComment(BuildContext context) {
  final comment = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: const _DialogTitle(Icons.thumb_down_alt_outlined, 'What went wrong?'),
      content: SizedBox(
        width: 420,
        child: TextField(
          controller: comment,
          minLines: 2,
          maxLines: 4,
          maxLength: 1000,
          decoration: const InputDecoration(hintText: 'Optional: wrong numbers, wrong table, unclear answer…'),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, comment.text.trim()), child: const Text('Send')),
      ],
    ),
  );
}

String _shorten(String text) => text.length > 80 ? '${text.substring(0, 77)}…' : text;

List<Widget> _actions(BuildContext context, String confirm) => [
  TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
  FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(confirm)),
];

Future<void> _run(BuildContext context, String success, Future<Object?> Function() action) async {
  try {
    await action();
    if (context.mounted) showToast(context, success);
  } on ApiException catch (e) {
    if (context.mounted) showToast(context, e.message, error: true);
  }
}

class _DialogTitle extends StatelessWidget {
  final IconData icon;
  final String text;

  const _DialogTitle(this.icon, this.text);

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 22, color: Theme.of(context).colorScheme.primary),
      const SizedBox(width: Space.sm),
      Flexible(child: Text(text)),
    ],
  );
}

class _Hint extends StatelessWidget {
  final String text;

  const _Hint(this.text);

  @override
  Widget build(BuildContext context) =>
      Text(text, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.of(context).muted));
}
