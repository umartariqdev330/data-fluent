import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../models/insights.dart';
import '../../theme/app_theme.dart';

/// Warm palette for multi-series charts (pie slices).
const chartPalette = Brand.chart;

/// One chart chosen by the server for the result data.
class ChartCard extends StatelessWidget {
  final ChartSpec spec;

  const ChartCard({super.key, required this.spec});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final app = AppColors.of(context);
    final icon = switch (spec.kind) {
      ChartKind.bar => Icons.bar_chart_rounded,
      ChartKind.line => Icons.show_chart_rounded,
      ChartKind.pie => Icons.donut_large_rounded,
      ChartKind.kpi => Icons.dashboard_outlined,
    };
    return Container(
      padding: const EdgeInsets.all(Space.xl - 4),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border.all(color: app.border),
        borderRadius: Radii.large,
        boxShadow: app.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(gradient: Brand.gradient, borderRadius: Radii.medium),
                child: Icon(icon, color: Colors.white, size: 22),
              ),
              const SizedBox(width: Space.md),
              Expanded(child: Text(spec.title, style: theme.textTheme.titleMedium)),
            ],
          ),
          const SizedBox(height: Space.lg),
          switch (spec.kind) {
            ChartKind.kpi => _Kpis(items: spec.items),
            ChartKind.pie => _Pie(spec: spec),
            ChartKind.line => SizedBox(height: 220, child: _Line(spec: spec)),
            ChartKind.bar => SizedBox(height: 220, child: _Bar(spec: spec)),
          },
        ],
      ),
    );
  }
}

String formatNumber(num value) {
  if (value.abs() >= 1e6) return '${(value / 1e6).toStringAsFixed(1)}M';
  if (value.abs() >= 1e4) return '${(value / 1e3).toStringAsFixed(1)}K';
  if (value is int || value == value.roundToDouble()) {
    return value.round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  }
  return value.toStringAsFixed(2);
}

String _short(String label, int max) => label.length <= max ? label : '${label.substring(0, max - 1)}…';

FlTitlesData _titles(BuildContext context, List<String> labels) {
  final muted = AppColors.of(context).muted;
  final every = math.max(1, (labels.length / 6).ceil()); // avoid overlapping labels
  return FlTitlesData(
    topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
    rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
    leftTitles: AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        reservedSize: 48,
        getTitlesWidget: (value, meta) => SideTitleWidget(
          meta: meta,
          child: Text(
            formatNumber(value).replaceFirst(RegExp(r'\.0(?=[KM]?$)'), ''),
            maxLines: 1,
            softWrap: false,
            style: TextStyle(fontSize: 10, color: muted),
          ),
        ),
      ),
    ),
    bottomTitles: AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        reservedSize: 28,
        interval: 1,
        getTitlesWidget: (value, meta) {
          final i = value.toInt();
          if (i < 0 || i >= labels.length || i % every != 0 || value != i) return const SizedBox.shrink();
          return SideTitleWidget(
            meta: meta,
            child: Text(_short(labels[i], 9), style: TextStyle(fontSize: 10, color: muted)),
          );
        },
      ),
    ),
  );
}

FlGridData _grid(BuildContext context) => FlGridData(
  drawVerticalLine: false,
  getDrawingHorizontalLine: (_) => FlLine(color: AppColors.of(context).border, strokeWidth: 1),
);

class _Bar extends StatelessWidget {
  final ChartSpec spec;

  const _Bar({required this.spec});

  @override
  Widget build(BuildContext context) {
    return BarChart(
      BarChartData(
        gridData: _grid(context),
        borderData: FlBorderData(show: false),
        titlesData: _titles(context, spec.labels),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipItem: (group, _, rod, _) => BarTooltipItem(
              '${spec.labels[group.x]}\n${formatNumber(rod.toY)} ${spec.valueLabel.toLowerCase()}',
              const TextStyle(color: Colors.white, fontSize: 12),
            ),
          ),
        ),
        barGroups: [
          for (var i = 0; i < spec.values.length; i++)
            BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: spec.values[i].toDouble(),
                  gradient: const LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [Color(0xFFEA580C), Color(0xFFFB923C)],
                  ),
                  width: spec.values.length > 8 ? 14 : 26,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  final ChartSpec spec;

  const _Line({required this.spec});

  @override
  Widget build(BuildContext context) {
    const line = Brand.orangeDeep;
    return LineChart(
      LineChartData(
        gridData: _grid(context),
        borderData: FlBorderData(show: false),
        titlesData: _titles(context, spec.labels),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipItems: (spots) => [
              for (final spot in spots)
                LineTooltipItem(
                  '${spec.labels[spot.x.toInt()]}\n${formatNumber(spot.y)}',
                  const TextStyle(color: Colors.white, fontSize: 12),
                ),
            ],
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: [for (var i = 0; i < spec.values.length; i++) FlSpot(i.toDouble(), spec.values[i].toDouble())],
            color: line,
            barWidth: 3,
            isCurved: true,
            preventCurveOverShooting: true,
            dotData: FlDotData(show: spec.values.length <= 24),
            belowBarData: BarAreaData(show: true, gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [line.withValues(alpha: 0.25), line.withValues(alpha: 0.0)],
            )),
          ),
        ],
      ),
    );
  }
}

class _Pie extends StatelessWidget {
  final ChartSpec spec;

  const _Pie({required this.spec});

  @override
  Widget build(BuildContext context) {
    final total = spec.values.fold<num>(0, (sum, v) => sum + v);
    final muted = AppColors.of(context).muted;
    return Row(
      children: [
        SizedBox(
          width: 160,
          height: 160,
          child: Stack(
            alignment: Alignment.center,
            children: [
              PieChart(
                PieChartData(
                  centerSpaceRadius: 44,
                  sectionsSpace: 2,
                  sections: [
                    for (var i = 0; i < spec.values.length; i++)
                      PieChartSectionData(
                        value: spec.values[i].toDouble(),
                        color: chartPalette[i % chartPalette.length],
                        radius: 36,
                        title: total == 0 ? '' : '${(spec.values[i] / total * 100).round()}%',
                        titleStyle: const TextStyle(fontSize: 10, color: Colors.white, fontWeight: FontWeight.w600),
                      ),
                  ],
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(formatNumber(total), style: Theme.of(context).textTheme.titleLarge),
                  Text('Total', style: TextStyle(fontSize: 11, color: muted)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: Space.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < spec.labels.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: chartPalette[i % chartPalette.length],
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          spec.labels[i],
                          style: const TextStyle(fontSize: 12),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(formatNumber(spec.values[i]), style: TextStyle(fontSize: 12, color: muted)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Kpis extends StatelessWidget {
  final List<KpiItem> items;

  const _Kpis({required this.items});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Wrap(
      spacing: Space.md,
      runSpacing: Space.md,
      children: [
        for (final item in items)
          Container(
            constraints: const BoxConstraints(minWidth: 120),
            padding: const EdgeInsets.all(Space.md),
            decoration: BoxDecoration(
              color: AppColors.of(context).tint,
              border: Border.all(color: theme.colorScheme.primary.withValues(alpha: 0.18)),
              borderRadius: Radii.medium,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.label, style: theme.textTheme.bodySmall?.copyWith(color: AppColors.of(context).muted)),
                const SizedBox(height: 2),
                Text(
                  formatNumber(item.value),
                  style: theme.textTheme.headlineSmall?.copyWith(color: theme.colorScheme.primary),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
