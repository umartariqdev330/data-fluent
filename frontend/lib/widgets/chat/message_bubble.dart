import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/chat_message.dart';
import '../../models/insights.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';
import '../app_logo.dart';
import '../feedback.dart';
import 'chart_card.dart';
import 'results_view.dart';

const _cardRadius = BorderRadius.all(Radius.circular(20));
const _actionGreen = Color(0xFF16A34A);
const _findingOrange = Color(0xFFF59E0B);

/// The user's question, right-aligned.
class UserBubble extends StatelessWidget {
  final String text;
  final DateTime? time;

  const UserBubble({super.key, required this.text, this.time});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerRight,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              decoration: BoxDecoration(
                gradient: Brand.gradient,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(22),
                  topRight: Radius.circular(22),
                  bottomLeft: Radius.circular(22),
                  bottomRight: Radius.circular(6),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Brand.orange.withValues(alpha: 0.3),
                    blurRadius: 14,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: SelectableText(
                text,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  height: 1.45,
                ),
              ),
            ),
            if (time != null) _Timestamp(time!),
          ],
        ),
      ),
    );
  }
}

/// An assistant answer: summary, query result, visualizations, key findings and recommended actions.
class AssistantMessage extends StatelessWidget {
  final ChatMessage message;
  final VoidCallback? onRetry;

  /// Downloads the branded Excel report for this answer.
  final Future<void> Function()? onDownloadExcel;

  /// Ways to reuse this answer (rate, pin, schedule, alert, share…). Null hides the toolbar actions.
  final AnswerActions? actions;

  /// Show the generated query under the answer (Settings > Show generated query).
  final bool showQuery;

  const AssistantMessage({
    super.key,
    required this.message,
    this.onRetry,
    this.onDownloadExcel,
    this.actions,
    this.showQuery = false,
  });

  String get _plainText {
    final insights = message.insights;
    if (insights == null) return message.content;
    return [
      insights.summary,
      if (insights.keyFindings.isNotEmpty) 'Key findings:\n${insights.keyFindings.map((f) => '- $f').join('\n')}',
      if (insights.recommendedActions.isNotEmpty)
        'Recommended actions:\n${insights.recommendedActions.map((a) => '- $a').join('\n')}',
    ].join('\n\n');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final app = AppColors.of(context);
    final insights = message.insights;
    final result = message.result;

    final summary = switch (message.status) {
      MessageStatus.error => _Callout(
        color: colors.error,
        icon: Icons.error_outline,
        title: "Couldn't answer that",
        text: message.content,
        action: onRetry == null
            ? null
            : TextButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Retry'),
              ),
      ),
      MessageStatus.clarification => _Callout(
        color: colors.primary,
        icon: Icons.help_outline,
        title: 'Needs clarification',
        text: message.content,
        footer: 'Reply below with more detail.',
      ),
      MessageStatus.ok => _Card(
        child: SelectableText(
          insights?.summary.isNotEmpty == true ? insights!.summary : message.content,
          style: theme.textTheme.bodyLarge?.copyWith(fontSize: 16, height: 1.55),
        ),
      ),
    };

    return _AssistantRow(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          summary,
          if (showQuery && message.query.isNotEmpty) ...[
            const SizedBox(height: Space.md),
            _CollapsibleQueryPanel(query: message.query),
          ],
          if (result != null) ...[
            const SizedBox(height: Space.lg),
            ResultsView(
              result: result,
              footer: onDownloadExcel == null ? null : _ExportButton(onPressed: onDownloadExcel!),
            ),
          ],
          if (message.visuals.isNotEmpty) ...[
            _Heading(icon: Icons.insert_chart_outlined, title: 'Visualizations', count: message.visuals.length),
            _Visuals(charts: message.visuals),
          ],
          if (insights != null && result != null && insights.keyFindings.isNotEmpty) ...[
            const SizedBox(height: Space.lg),
            _FindingsCard(findings: insights.keyFindings),
          ],
          if (insights != null && result != null) ...[
            const SizedBox(height: Space.lg),
            _ActionsCard(actions: insights.recommendedActions),
          ],
          Row(
            children: [
              _Timestamp(message.createdAt),
              const Spacer(),
              if (actions?.onRate != null && message.status != MessageStatus.clarification) ...[
                _RateButton(
                  icon: message.feedback == 'up' ? Icons.thumb_up_alt : Icons.thumb_up_alt_outlined,
                  tooltip: 'Good answer',
                  active: message.feedback == 'up',
                  onPressed: () => actions!.onRate!(message.feedback == 'up' ? '' : 'up'),
                ),
                _RateButton(
                  icon: message.feedback == 'down' ? Icons.thumb_down_alt : Icons.thumb_down_alt_outlined,
                  tooltip: 'Bad answer',
                  active: message.feedback == 'down',
                  onPressed: () => actions!.onRate!(message.feedback == 'down' ? '' : 'down'),
                ),
              ],
              if (actions?.onPin != null)
                IconButton(
                  tooltip: actions!.isPinned ? 'Unpin from dashboard' : 'Pin to dashboard',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    actions!.isPinned ? Icons.push_pin : Icons.push_pin_outlined,
                    size: 16,
                    color: actions!.isPinned ? Theme.of(context).colorScheme.primary : app.muted,
                  ),
                  onPressed: actions!.onPin,
                ),
              IconButton(
                tooltip: 'Copy answer',
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.content_copy_outlined, size: 15, color: app.muted),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: _plainText));
                  showToast(context, 'Answer copied');
                },
              ),
              if (actions != null && actions!.hasMenu && result != null) _MoreMenu(actions: actions!),
            ],
          ),
        ],
      ),
    );
  }
}

/// Callbacks for reusing an answer. Any left null is hidden.
class AnswerActions {
  final ValueChanged<String>? onRate;
  final VoidCallback? onPin;
  final VoidCallback? onSchedule;
  final VoidCallback? onShare;
  final VoidCallback? onPdf;
  final bool isPinned;

  const AnswerActions({
    this.onRate,
    this.onPin,
    this.onSchedule,
    this.onShare,
    this.onPdf,
    this.isPinned = false,
  });

  bool get hasMenu => [onPin, onSchedule, onShare, onPdf].any((a) => a != null);
}

class _RateButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool active;
  final VoidCallback onPressed;

  const _RateButton({required this.icon, required this.tooltip, required this.active, required this.onPressed});

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    visualDensity: VisualDensity.compact,
    icon: Icon(
      icon,
      size: 16,
      color: active ? Theme.of(context).colorScheme.primary : AppColors.of(context).muted,
    ),
    onPressed: onPressed,
  );
}

class _MoreMenu extends StatelessWidget {
  final AnswerActions actions;

  const _MoreMenu({required this.actions});

  @override
  Widget build(BuildContext context) {
    final items = <(IconData, String, VoidCallback?)>[
      (
        actions.isPinned ? Icons.push_pin : Icons.push_pin_outlined,
        actions.isPinned ? 'Unpin from dashboard' : 'Pin to dashboard',
        actions.onPin,
      ),
      (Icons.schedule_rounded, 'Schedule as report', actions.onSchedule),
      (Icons.picture_as_pdf_outlined, 'Download PDF', actions.onPdf),
      (Icons.ios_share_rounded, 'Share link', actions.onShare),
    ];
    return PopupMenuButton<VoidCallback>(
      tooltip: 'More actions',
      icon: Icon(Icons.more_horiz_rounded, size: 18, color: AppColors.of(context).muted),
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        for (final (icon, label, action) in items)
          if (action != null)
            PopupMenuItem(
              value: action,
              child: Row(children: [Icon(icon, size: 18), const SizedBox(width: Space.md), Text(label)]),
            ),
      ],
    );
  }
}

/// Shown while the backend generates and runs the query.
class PendingAnswer extends StatelessWidget {
  const PendingAnswer({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;

    return _AssistantRow(
      child: Semantics(
        liveRegion: true,
        label: '$appName is looking into your data',
        child: _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: primary),
                  ),
                  const SizedBox(width: Space.md),
                  Flexible(
                    child: Text(
                      '$appName is analyzing schema and generating a safe query…',
                      style: TextStyle(
                        color: theme.colorScheme.onSurface,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Space.sm),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.shield_outlined,
                      size: 12,
                      color: Color(0xFF10B981),
                    ),
                    SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        'Strict Read-Only Validation · Auto-Rollback Active',
                        style: TextStyle(
                          color: Color(0xFF10B981),
                          fontWeight: FontWeight.w600,
                          fontSize: 10,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// App mark and name above the answer, which uses the full width.
class _AssistantRow extends StatelessWidget {
  final Widget child;

  const _AssistantRow({required this.child});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const ExcludeSemantics(child: AppLogo(size: 36, showName: false)),
            const SizedBox(width: Space.md),
            Text(appName, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(width: Space.sm),
            Flexible(
              child: Text(
                'Data assistant',
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.of(context).muted),
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.md),
        child,
      ],
    );
  }
}

/// White rounded card used for each part of an answer.
class _Card extends StatelessWidget {
  final Widget child;
  final Color? accent;

  const _Card({required this.child, this.accent});

  @override
  Widget build(BuildContext context) {
    final app = AppColors.of(context);
    final card = Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Space.xl - 4),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border.all(color: app.border),
        borderRadius: _cardRadius,
      ),
      child: child,
    );
    if (accent == null) return card;
    // A coloured strip on the left edge (used for recommended actions).
    return Container(
      padding: const EdgeInsets.only(left: 4),
      decoration: BoxDecoration(color: accent, borderRadius: _cardRadius),
      child: card,
    );
  }
}

class _Heading extends StatelessWidget {
  final IconData icon;
  final String title;
  final int? count;

  const _Heading({required this.icon, required this.title, this.count});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: Space.xl, bottom: Space.md),
      child: Row(
        children: [
          Icon(icon, size: 22, color: theme.colorScheme.primary),
          const SizedBox(width: Space.sm),
          Text(title, style: theme.textTheme.titleMedium),
          if (count != null) ...[const SizedBox(width: Space.sm), CountChip('$count')],
        ],
      ),
    );
  }
}

/// Charts chosen by the server for this data: two per row on wide screens.
class _Visuals extends StatelessWidget {
  final List<ChartSpec> charts;

  const _Visuals({required this.charts});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 640 && charts.length > 1 ? 2 : 1;
        final width = (constraints.maxWidth - Space.md * (columns - 1)) / columns;
        return Wrap(
          spacing: Space.md,
          runSpacing: Space.md,
          children: [
            for (final chart in charts)
              SizedBox(
                width: width,
                child: ChartCard(spec: chart),
              ),
          ],
        );
      },
    );
  }
}

class _FindingsCard extends StatelessWidget {
  final List<Finding> findings;

  const _FindingsCard({required this.findings});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.auto_awesome, color: _findingOrange, size: 22),
              const SizedBox(width: Space.sm),
              Text('Key findings', style: theme.textTheme.titleMedium),
              const SizedBox(width: Space.sm),
              CountChip('${findings.length}'),
            ],
          ),
          for (var i = 0; i < findings.length; i++)
            Padding(
              padding: const EdgeInsets.only(top: Space.lg),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: primary.withValues(alpha: 0.08), shape: BoxShape.circle),
                    child: Text(
                      '${i + 1}',
                      style: TextStyle(color: primary, fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                  ),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (findings[i].title.isNotEmpty)
                          Text(findings[i].title, style: theme.textTheme.titleSmall?.copyWith(fontSize: 15)),
                        Text(
                          findings[i].detail,
                          style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.of(context).muted, height: 1.5),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _ActionsCard extends StatelessWidget {
  final List<String> actions;

  const _ActionsCard({required this.actions});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = AppColors.of(context).muted;
    return _Card(
      accent: _actionGreen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.tips_and_updates, color: _actionGreen, size: 22),
              const SizedBox(width: Space.sm),
              Text('Recommended actions', style: theme.textTheme.titleMedium),
            ],
          ),
          if (actions.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: Space.md),
              child: Text(
                'Turn on AI insights in Settings to get recommended actions for your results.',
                style: theme.textTheme.bodyMedium?.copyWith(color: muted),
              ),
            ),
          for (final action in actions)
            Padding(
              padding: const EdgeInsets.only(top: Space.md),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.check_circle_outline, color: _actionGreen, size: 20),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Text(action, style: theme.textTheme.bodyMedium?.copyWith(color: muted, height: 1.5)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Callout extends StatelessWidget {
  final Color color;
  final IconData icon;
  final String title;
  final String text;
  final String? footer;
  final Widget? action;

  const _Callout({
    required this.color,
    required this.icon,
    required this.title,
    required this.text,
    this.footer,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final parts = text.split('💡 Suggestion:');
    final mainText = parts[0].trim();
    final suggestion = parts.length > 1 ? parts[1].trim() : null;

    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        border: Border.all(color: color.withValues(alpha: 0.3)),
        borderRadius: _cardRadius,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: Space.sm),
              Text(title, style: theme.textTheme.labelLarge?.copyWith(color: color)),
            ],
          ),
          const SizedBox(height: Space.xs),
          SelectableText(mainText, style: theme.textTheme.bodyMedium?.copyWith(height: 1.45)),
          if (suggestion != null) ...[
            const SizedBox(height: Space.sm),
            Container(
              padding: const EdgeInsets.all(Space.md),
              decoration: BoxDecoration(
                color: Colors.amber.withValues(alpha: 0.12),
                borderRadius: Radii.medium,
                border: Border.all(color: Colors.amber.withValues(alpha: 0.35)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.lightbulb_outline_rounded, color: Colors.amber, size: 18),
                  const SizedBox(width: Space.sm),
                  Expanded(
                    child: SelectableText(
                      'Suggested Correction:\n$suggestion',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSurface,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (footer != null) ...[
            const SizedBox(height: Space.xs),
            Text(footer!, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ],
          if (action != null) Align(alignment: Alignment.centerLeft, child: action),
        ],
      ),
    );
  }
}

class _CollapsibleQueryPanel extends StatefulWidget {
  final String query;

  const _CollapsibleQueryPanel({required this.query});

  @override
  State<_CollapsibleQueryPanel> createState() => _CollapsibleQueryPanelState();
}

class _CollapsibleQueryPanelState extends State<_CollapsibleQueryPanel> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final app = AppColors.of(context);

    return Container(
      decoration: BoxDecoration(
        color: app.codeBackground,
        borderRadius: Radii.medium,
        border: Border.all(color: app.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            borderRadius: Radii.medium,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.sm),
              child: Row(
                children: [
                  Icon(Icons.terminal_rounded, size: 16, color: theme.colorScheme.primary),
                  const SizedBox(width: Space.sm),
                  Text(
                    'Generated Query',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.copy_rounded, size: 14),
                    tooltip: 'Copy query',
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: widget.query));
                      showToast(context, 'Query copied');
                    },
                  ),
                  Icon(
                    _expanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                    size: 18,
                    color: app.muted,
                  ),
                ],
              ),
            ),
          ),
          if (_expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.md, 0, Space.md, Space.md),
              child: SelectableText(
                widget.query,
                style: monoFont.copyWith(fontSize: 12, height: 1.5),
              ),
            ),
        ],
      ),
    );
  }
}

class _Timestamp extends StatelessWidget {
  final DateTime time;

  const _Timestamp(this.time);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: Space.xs),
      child: Text(clockTime(time), style: TextStyle(fontSize: 11, color: AppColors.of(context).muted)),
    );
  }
}

/// Full-width "Export to Excel" button with a busy state.
class _ExportButton extends StatefulWidget {
  final Future<void> Function() onPressed;

  const _ExportButton({required this.onPressed});

  @override
  State<_ExportButton> createState() => _ExportButtonState();
}

class _ExportButtonState extends State<_ExportButton> {
  bool _busy = false;

  Future<void> _run() async {
    setState(() => _busy = true);
    try {
      await widget.onPressed();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: _busy ? null : _run,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: Radii.medium),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
      icon: _busy
          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
          : const Icon(Icons.download_rounded),
      label: const Text('Export to Excel'),
    );
  }
}
