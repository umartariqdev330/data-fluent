import 'insights.dart';

DateTime? _date(dynamic value) => value is String ? DateTime.tryParse(value) : null;

enum AlertOperator {
  gt('gt', 'is above'),
  lt('lt', 'is below'),
  gte('gte', 'is at least'),
  lte('lte', 'is at most'),
  changeUp('change_up_pct', 'rises by (%)'),
  changeDown('change_down_pct', 'falls by (%)');

  final String value;
  final String label;

  const AlertOperator(this.value, this.label);

  static AlertOperator fromValue(String value) =>
      values.firstWhere((op) => op.value == value, orElse: () => AlertOperator.gt);
}

class DataAlert {
  static const rowCount = '__rows__';

  final String id;
  final String name;
  final String question;
  final String connectionId;
  final String connectionName;
  final String column;
  final AlertOperator operator;
  final double threshold;
  final String frequency;
  final String recipientEmail;
  final bool isEnabled;
  final String description;
  final double? lastValue;
  final DateTime? lastCheckedAt;
  final DateTime? lastTriggeredAt;
  final String lastStatus;
  final String lastError;
  final DateTime? nextCheckAt;

  const DataAlert({
    required this.id,
    required this.name,
    required this.question,
    required this.connectionId,
    required this.connectionName,
    required this.column,
    required this.operator,
    required this.threshold,
    required this.frequency,
    required this.recipientEmail,
    required this.isEnabled,
    required this.description,
    this.lastValue,
    this.lastCheckedAt,
    this.lastTriggeredAt,
    this.lastStatus = '',
    this.lastError = '',
    this.nextCheckAt,
  });

  factory DataAlert.fromJson(Map<String, dynamic> json) => DataAlert(
    id: json['_id'] as String,
    name: (json['name'] as String?) ?? '',
    question: (json['question'] as String?) ?? '',
    connectionId: (json['connection_id'] as String?) ?? '',
    connectionName: (json['connection_name'] as String?) ?? '',
    column: (json['column'] as String?) ?? rowCount,
    operator: AlertOperator.fromValue((json['operator'] as String?) ?? 'gt'),
    threshold: ((json['threshold'] as num?) ?? 0).toDouble(),
    frequency: (json['frequency'] as String?) ?? 'daily',
    recipientEmail: (json['recipient_email'] as String?) ?? '',
    isEnabled: (json['is_enabled'] as bool?) ?? true,
    description: (json['description'] as String?) ?? '',
    lastValue: (json['last_value'] as num?)?.toDouble(),
    lastCheckedAt: _date(json['last_checked_at']),
    lastTriggeredAt: _date(json['last_triggered_at']),
    lastStatus: (json['last_status'] as String?) ?? '',
    lastError: (json['last_error'] as String?) ?? '',
    nextCheckAt: _date(json['next_check_at']),
  );
}

class AppNotification {
  final String id;
  final String kind;
  final String title;
  final String body;
  final String linkType;
  final String linkId;
  final bool read;
  final DateTime createdAt;

  const AppNotification({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.linkType,
    required this.linkId,
    required this.read,
    required this.createdAt,
  });

  factory AppNotification.fromJson(Map<String, dynamic> json) => AppNotification(
    id: json['_id'] as String,
    kind: (json['kind'] as String?) ?? 'system',
    title: (json['title'] as String?) ?? '',
    body: (json['body'] as String?) ?? '',
    linkType: (json['link_type'] as String?) ?? '',
    linkId: (json['link_id'] as String?) ?? '',
    read: (json['read'] as bool?) ?? false,
    createdAt: _date(json['created_at']) ?? DateTime.now(),
  );
}

class TeamMember {
  final String id;
  final String email;
  final String name;
  final String role;
  final String status;
  final String ownerName;
  final String ownerEmail;
  final DateTime? invitedAt;

  const TeamMember({
    required this.id,
    required this.email,
    required this.name,
    required this.role,
    required this.status,
    required this.ownerName,
    required this.ownerEmail,
    this.invitedAt,
  });

  factory TeamMember.fromJson(Map<String, dynamic> json) => TeamMember(
    id: json['_id'] as String,
    email: (json['email'] as String?) ?? '',
    name: (json['name'] as String?) ?? '',
    role: (json['role'] as String?) ?? 'viewer',
    status: (json['status'] as String?) ?? 'pending',
    ownerName: (json['owner_name'] as String?) ?? '',
    ownerEmail: (json['owner_email'] as String?) ?? '',
    invitedAt: _date(json['invited_at']),
  );

  bool get pending => status == 'pending';
}

class TeamOverview {
  final List<TeamMember> members;
  final List<TeamMember> memberships;
  final List<TeamMember> invitations;

  const TeamOverview({required this.members, required this.memberships, required this.invitations});

  factory TeamOverview.fromJson(Map<String, dynamic> json) {
    List<TeamMember> list(String key) =>
        [for (final item in (json[key] as List?) ?? const []) TeamMember.fromJson(item as Map<String, dynamic>)];
    return TeamOverview(members: list('members'), memberships: list('memberships'), invitations: list('invitations'));
  }
}

/// A chat answer pinned to the dashboard, with its chart re-computed from live data.
class PinnedChart {
  final String id;
  final String title;
  final String question;
  final String query;
  final String connectionId;
  final String connectionName;
  final ChartSpec? chart;
  final int rowCount;
  final DateTime? refreshedAt;
  final String error;

  const PinnedChart({
    required this.id,
    required this.title,
    required this.question,
    this.query = '',
    required this.connectionId,
    required this.connectionName,
    this.chart,
    this.rowCount = 0,
    this.refreshedAt,
    this.error = '',
  });

  factory PinnedChart.fromJson(Map<String, dynamic> json) => PinnedChart(
    id: json['_id'] as String,
    title: (json['title'] as String?) ?? '',
    question: (json['question'] as String?) ?? '',
    query: (json['query'] as String?) ?? '',
    connectionId: (json['connection_id'] as String?) ?? '',
    connectionName: (json['connection_name'] as String?) ?? '',
    chart: json['chart'] == null ? null : ChartSpec.fromJson(json['chart'] as Map<String, dynamic>),
    rowCount: (json['row_count'] as int?) ?? 0,
    refreshedAt: _date(json['refreshed_at']),
    error: (json['error'] as String?) ?? '',
  );
}

class UsageTotals {
  final int actions;
  final int aiCalls;
  final int inputTokens;
  final int outputTokens;
  final double costUsd;

  const UsageTotals({
    this.actions = 0,
    this.aiCalls = 0,
    this.inputTokens = 0,
    this.outputTokens = 0,
    this.costUsd = 0,
  });

  factory UsageTotals.fromJson(Map<String, dynamic>? json) => UsageTotals(
    actions: (json?['actions'] as num?)?.toInt() ?? 0,
    aiCalls: (json?['ai_calls'] as num?)?.toInt() ?? 0,
    inputTokens: (json?['input_tokens'] as num?)?.toInt() ?? 0,
    outputTokens: (json?['output_tokens'] as num?)?.toInt() ?? 0,
    costUsd: (json?['cost_usd'] as num?)?.toDouble() ?? 0,
  );

  int get tokens => inputTokens + outputTokens;
}

class DailyCount {
  final DateTime date;
  final int count;

  const DailyCount(this.date, this.count);

  factory DailyCount.fromJson(Map<String, dynamic> json) =>
      DailyCount(DateTime.parse(json['date'] as String), (json['count'] as num).toInt());
}

class UsageReport {
  final UsageTotals today;
  final UsageTotals period;
  final int periodDays;
  final Map<String, int> byKind;
  final List<DailyCount> daily;

  const UsageReport({
    required this.today,
    required this.period,
    required this.periodDays,
    required this.byKind,
    required this.daily,
  });

  factory UsageReport.fromJson(Map<String, dynamic> json) => UsageReport(
    today: UsageTotals.fromJson(json['today'] as Map<String, dynamic>?),
    period: UsageTotals.fromJson(json['period'] as Map<String, dynamic>?),
    periodDays: (json['period_days'] as int?) ?? 30,
    byKind: {
      for (final entry in ((json['by_kind'] as Map?) ?? const {}).entries) '${entry.key}': (entry.value as num).toInt(),
    },
    daily: [for (final d in (json['daily'] as List?) ?? const []) DailyCount.fromJson(d as Map<String, dynamic>)],
  );
}

class ShareLink {
  final String id;
  final String messageId;
  final String format;
  final DateTime expiresAt;
  final int downloads;
  final String url;

  const ShareLink({
    required this.id,
    required this.messageId,
    required this.format,
    required this.expiresAt,
    required this.downloads,
    this.url = '',
  });

  factory ShareLink.fromJson(Map<String, dynamic> json) => ShareLink(
    id: json['_id'] as String,
    messageId: (json['message_id'] as String?) ?? '',
    format: (json['file_format'] as String?) ?? 'pdf',
    expiresAt: _date(json['expires_at']) ?? DateTime.now(),
    downloads: (json['downloads'] as int?) ?? 0,
    url: (json['url'] as String?) ?? '',
  );
}
