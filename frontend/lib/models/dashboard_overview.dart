class DashboardTableSummary {
  final String connectionId;
  final String connectionName;
  final String dbType;
  final String name;
  final int columnCount;
  final int? rowCount;
  final List<String> primaryKeys;
  final List<String> numericColumns;
  final List<String> dateColumns;
  final List<String> categoricalColumns;
  final List<Map<String, dynamic>> columns;

  const DashboardTableSummary({
    required this.connectionId,
    required this.connectionName,
    required this.dbType,
    required this.name,
    required this.columnCount,
    this.rowCount,
    this.primaryKeys = const [],
    this.numericColumns = const [],
    this.dateColumns = const [],
    this.categoricalColumns = const [],
    this.columns = const [],
  });

  factory DashboardTableSummary.fromJson(Map<String, dynamic> json) => DashboardTableSummary(
        connectionId: (json['connection_id'] as String?) ?? '',
        connectionName: (json['connection_name'] as String?) ?? '',
        dbType: (json['db_type'] as String?) ?? '',
        name: (json['name'] as String?) ?? '',
        columnCount: (json['column_count'] as int?) ?? 0,
        rowCount: json['row_count'] as int?,
        primaryKeys: List<String>.from((json['primary_keys'] as List?) ?? const []),
        numericColumns: List<String>.from((json['numeric_columns'] as List?) ?? const []),
        dateColumns: List<String>.from((json['date_columns'] as List?) ?? const []),
        categoricalColumns: List<String>.from((json['categorical_columns'] as List?) ?? const []),
        columns: List<Map<String, dynamic>>.from((json['columns'] as List?) ?? const []),
      );
}

class DashboardOverviewData {
  final int connectionsCount;
  final int verifiedConnections;
  final int totalTables;
  final int totalColumns;
  final List<DashboardTableSummary> tables;
  final int scheduledReportsCount;
  final List<Map<String, dynamic>> recentConversations;

  /// Real activity numbers for the dashboard tiles.
  final int questionsThisWeek;
  final int reportsRunThisWeek;
  final int pinnedCount;
  final int activeAlerts;

  const DashboardOverviewData({
    this.questionsThisWeek = 0,
    this.reportsRunThisWeek = 0,
    this.pinnedCount = 0,
    this.activeAlerts = 0,
    required this.connectionsCount,
    required this.verifiedConnections,
    required this.totalTables,
    required this.totalColumns,
    required this.tables,
    required this.scheduledReportsCount,
    required this.recentConversations,
  });

  factory DashboardOverviewData.fromJson(Map<String, dynamic> json) => DashboardOverviewData(
        questionsThisWeek: (json['questions_this_week'] as int?) ?? 0,
        reportsRunThisWeek: (json['reports_run_this_week'] as int?) ?? 0,
        pinnedCount: (json['pinned_count'] as int?) ?? 0,
        activeAlerts: (json['active_alerts'] as int?) ?? 0,
        connectionsCount: (json['connections_count'] as int?) ?? 0,
        verifiedConnections: (json['verified_connections'] as int?) ?? 0,
        totalTables: (json['total_tables'] as int?) ?? 0,
        totalColumns: (json['total_columns'] as int?) ?? 0,
        tables: ((json['tables'] as List?) ?? const [])
            .map((t) => DashboardTableSummary.fromJson(t as Map<String, dynamic>))
            .toList(),
        scheduledReportsCount: (json['scheduled_reports_count'] as int?) ?? 0,
        recentConversations: List<Map<String, dynamic>>.from((json['recent_conversations'] as List?) ?? const []),
      );
}
