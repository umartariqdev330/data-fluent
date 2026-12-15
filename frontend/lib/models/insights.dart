/// One key finding: a short title and a sentence with the numbers.
class Finding {
  final String title;
  final String detail;

  const Finding(this.title, this.detail);

  /// Findings are {"title", "detail"}; older answers stored plain strings.
  factory Finding.fromJson(dynamic json) =>
      json is Map ? Finding('${json['title'] ?? ''}', '${json['detail'] ?? ''}') : Finding('', '$json');

  @override
  String toString() => title.isEmpty ? detail : '$title: $detail';
}

/// Summary, findings and actions for one answer (written by the AI from statistics, or by rules).
class ResultInsights {
  final String summary;
  final List<Finding> keyFindings;
  final List<String> recommendedActions;
  final bool fromAi;

  const ResultInsights({
    required this.summary,
    required this.keyFindings,
    required this.recommendedActions,
    required this.fromAi,
  });

  factory ResultInsights.fromJson(Map<String, dynamic> json) => ResultInsights(
    summary: (json['summary'] as String?) ?? '',
    keyFindings: [for (final f in (json['key_findings'] as List?) ?? const []) Finding.fromJson(f)],
    recommendedActions: List<String>.from((json['recommended_actions'] as List?) ?? const []),
    fromAi: json['source'] == 'ai',
  );
}

enum ChartKind { bar, line, pie, kpi }

class KpiItem {
  final String label;
  final num value;

  const KpiItem(this.label, this.value);
}

/// A chart chosen by the server for the shape of the result data.
class ChartSpec {
  final ChartKind kind;
  final String title;
  final List<String> labels;
  final List<num> values;
  final String valueLabel;
  final List<KpiItem> items;

  const ChartSpec({
    required this.kind,
    required this.title,
    this.labels = const [],
    this.values = const [],
    this.valueLabel = '',
    this.items = const [],
  });

  factory ChartSpec.fromJson(Map<String, dynamic> json) => ChartSpec(
    kind: ChartKind.values.firstWhere((k) => k.name == json['type'], orElse: () => ChartKind.bar),
    title: (json['title'] as String?) ?? '',
    labels: [for (final label in (json['labels'] as List?) ?? const []) '$label'],
    values: [for (final value in (json['values'] as List?) ?? const []) (value as num?) ?? 0],
    valueLabel: (json['value_label'] as String?) ?? '',
    items: [
      for (final item in (json['items'] as List?) ?? const [])
        KpiItem('${item['label']}', (item['value'] as num?) ?? 0),
    ],
  );
}
