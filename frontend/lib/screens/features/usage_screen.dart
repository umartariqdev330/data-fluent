import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../models/workspace_models.dart';
import '../../services/workspace_services.dart';
import '../../theme/app_theme.dart';
import '../../widgets/async_body.dart';
import '../../widgets/page_layout.dart';
import '../../widgets/stat_card.dart';

const _kindLabels = {
  'question': 'Questions',
  'cross_db': 'Cross-database queries',
  'practice': 'Practice queries',
};

/// The user's own AI usage: questions, AI calls, tokens and estimated cost.
class UsageScreen extends StatefulWidget {
  const UsageScreen({super.key});

  @override
  State<UsageScreen> createState() => _UsageScreenState();
}

class _UsageScreenState extends State<UsageScreen> {
  final _service = UsageService();
  late Future<UsageReport> _report = _service.mine();

  void _reload() => setState(() => _report = _service.mine());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Usage')),
      body: AsyncBody<UsageReport>(
        future: _report,
        onRetry: _reload,
        maxWidth: 900,
        builder: (context, report) => PageBody(
          maxWidth: 900,
          onRefresh: () async => _reload(),
          children: [
            ResponsiveGrid(
              minItemWidth: 200,
              maxColumns: 4,
              children: [
                StatCard(
                  icon: Icons.today_outlined,
                  label: 'Today',
                  value: report.today.actions,
                  caption: 'questions and queries',
                ),
                StatCard(
                  icon: Icons.forum_outlined,
                  label: 'Actions (${report.periodDays} days)',
                  value: report.period.actions,
                ),
                StatCard(
                  icon: Icons.memory_outlined,
                  label: 'AI tokens (${report.periodDays} days)',
                  text: _compact(report.period.tokens),
                  caption: '${report.period.aiCalls} AI calls',
                ),
                StatCard(
                  icon: Icons.payments_outlined,
                  label: 'Estimated AI cost',
                  text: '\$${report.period.costUsd.toStringAsFixed(report.period.costUsd < 1 ? 4 : 2)}',
                  caption: 'Last ${report.periodDays} days',
                ),
              ],
            ),
            const SectionHeader('Activity per day'),
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Space.md, Space.lg, Space.lg, Space.md),
                child: SizedBox(height: 220, child: _DailyChart(days: report.daily)),
              ),
            ),
            const SectionHeader('By type'),
            Card(
              child: Column(
                children: [
                  if (report.byKind.isEmpty)
                    const ListTile(title: Text('No activity yet')),
                  for (final entry in report.byKind.entries)
                    ListTile(
                      title: Text(_kindLabels[entry.key] ?? entry.key),
                      trailing: Text('${entry.value}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                ],
              ),
            ),
            const SizedBox(height: Space.lg),
            Text(
              'Costs are estimates from token counts. Only counts are stored: never your questions or data.',
              style: TextStyle(color: AppColors.of(context).muted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  static String _compact(int value) {
    if (value >= 1000000) return '${(value / 1000000).toStringAsFixed(1)}M';
    if (value >= 1000) return '${(value / 1000).toStringAsFixed(1)}K';
    return '$value';
  }
}

class _DailyChart extends StatelessWidget {
  final List<DailyCount> days;

  const _DailyChart({required this.days});

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final muted = AppColors.of(context).muted;
    final maxY = days.fold<int>(0, (m, d) => d.count > m ? d.count : m);
    return BarChart(
      BarChartData(
        maxY: (maxY == 0 ? 1 : maxY * 1.2).toDouble(),
        gridData: const FlGridData(show: false),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              getTitlesWidget: (value, meta) =>
                  Text(value == value.roundToDouble() ? '${value.toInt()}' : '', style: TextStyle(fontSize: 10, color: muted)),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              getTitlesWidget: (value, meta) {
                final i = value.toInt();
                if (i < 0 || i >= days.length || (i % 5 != 0 && i != days.length - 1)) return const SizedBox.shrink();
                final d = days[i].date;
                return Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('${d.day}/${d.month}', style: TextStyle(fontSize: 10, color: muted)),
                );
              },
            ),
          ),
        ),
        barGroups: [
          for (var i = 0; i < days.length; i++)
            BarChartGroupData(
              x: i,
              barRods: [BarChartRodData(toY: days[i].count.toDouble(), color: primary, width: 8, borderRadius: BorderRadius.circular(3))],
            ),
        ],
      ),
    );
  }
}
