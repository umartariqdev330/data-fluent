class ScheduledReport {
  final String id;
  final String name;
  final String? connectionId;
  final String connectionName;
  final String dbType;
  final String query;
  final String frequency;
  final String executionTime;
  final String timezone;
  final String outputFormat;
  final bool isEnabled;
  final DateTime? lastRunAt;
  final DateTime? nextRunAt;
  final String lastRunStatus;
  final DateTime createdAt;

  const ScheduledReport({
    required this.id,
    required this.name,
    this.connectionId,
    this.connectionName = '',
    this.dbType = '',
    required this.query,
    this.frequency = 'daily',
    this.executionTime = '09:00',
    this.timezone = 'UTC',
    this.outputFormat = 'csv',
    this.isEnabled = true,
    this.lastRunAt,
    this.nextRunAt,
    this.lastRunStatus = '',
    required this.createdAt,
  });

  String get title => name;
  String get prompt => query;
  String get deliveryTime => executionTime;
  String get format => outputFormat;

  factory ScheduledReport.fromJson(Map<String, dynamic> json) => ScheduledReport(
        id: json['_id'] as String,
        name: (json['title'] as String?) ?? (json['name'] as String?) ?? '',
        connectionId: json['connection_id'] as String?,
        connectionName: (json['connection_name'] as String?) ?? '',
        dbType: (json['db_type'] as String?) ?? '',
        query: (json['prompt'] as String?) ?? (json['query'] as String?) ?? '',
        frequency: (json['frequency'] as String?) ?? 'daily',
        executionTime: (json['delivery_time'] as String?) ?? (json['execution_time'] as String?) ?? '09:00',
        timezone: (json['timezone'] as String?) ?? 'UTC',
        outputFormat: (json['format'] as String?) ?? (json['output_format'] as String?) ?? 'csv',
        isEnabled: (json['is_enabled'] as bool?) ?? true,
        lastRunAt: json['last_run_at'] != null ? DateTime.tryParse(json['last_run_at'] as String) : null,
        nextRunAt: json['next_run_at'] != null ? DateTime.tryParse(json['next_run_at'] as String) : null,
        lastRunStatus: (json['last_run_status'] as String?) ?? '',
        createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ?? DateTime.now(),
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'title': name,
        if (connectionId != null) 'connection_id': connectionId,
        'query': query,
        'prompt': query,
        'frequency': frequency,
        'execution_time': executionTime,
        'delivery_time': executionTime,
        'timezone': timezone,
        'output_format': outputFormat,
        'format': outputFormat,
        'is_enabled': isEnabled,
      };
}

class ReportExecutionItem {
  final String id;
  final String reportId;
  final String reportName;
  final String status;
  final int rowCount;
  final String fileName;
  final int fileSizeBytes;
  final String errorMessage;
  final int durationMs;
  final DateTime startedAt;
  final DateTime? completedAt;

  const ReportExecutionItem({
    required this.id,
    required this.reportId,
    required this.reportName,
    required this.status,
    required this.rowCount,
    required this.fileName,
    required this.fileSizeBytes,
    required this.errorMessage,
    required this.durationMs,
    required this.startedAt,
    this.completedAt,
  });

  factory ReportExecutionItem.fromJson(Map<String, dynamic> json) => ReportExecutionItem(
        id: json['_id'] as String,
        reportId: (json['report_id'] as String?) ?? '',
        reportName: (json['report_name'] as String?) ?? '',
        status: (json['status'] as String?) ?? 'pending',
        rowCount: (json['row_count'] as int?) ?? 0,
        fileName: (json['file_name'] as String?) ?? '',
        fileSizeBytes: (json['file_size_bytes'] as int?) ?? 0,
        errorMessage: (json['error_message'] as String?) ?? '',
        durationMs: (json['duration_ms'] as int?) ?? 0,
        startedAt: DateTime.tryParse(json['started_at'] as String? ?? '') ?? DateTime.now(),
        completedAt: json['completed_at'] != null ? DateTime.tryParse(json['completed_at'] as String) : null,
      );
}
