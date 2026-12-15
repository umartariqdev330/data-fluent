import 'dart:typed_data';

import '../models/scheduled_report.dart';
import 'api_client.dart';

class ReportService {
  final ApiClient _api = ApiClient.instance;

  Future<List<ScheduledReport>> getReports() async {
    final data = await _api.get('/reports/') as List;
    return data.map((item) => ScheduledReport.fromJson(item as Map<String, dynamic>)).toList();
  }

  Future<ScheduledReport> createReport(Map<String, dynamic> body) async {
    final data = await _api.post('/reports/', body) as Map<String, dynamic>;
    return ScheduledReport.fromJson(data);
  }

  /// Schedules a chat answer: the report re-runs the answer's validated query.
  Future<ScheduledReport> fromAnswer(String messageId, Map<String, dynamic> body) async {
    final data = await _api.post('/reports/from-answer/$messageId/', body) as Map<String, dynamic>;
    return ScheduledReport.fromJson(data);
  }

  Future<ScheduledReport> updateReport(String id, Map<String, dynamic> body) async {
    final data = await _api.patch('/reports/$id/', body) as Map<String, dynamic>;
    return ScheduledReport.fromJson(data);
  }

  Future<void> deleteReport(String id) async {
    await _api.delete('/reports/$id/');
  }

  Future<ScheduledReport> toggleReport(String id) async {
    final data = await _api.post('/reports/$id/toggle/') as Map<String, dynamic>;
    return ScheduledReport.fromJson(data);
  }

  Future<ReportExecutionItem> runReport(String id) async {
    final data = await _api.post('/reports/$id/run/') as Map<String, dynamic>;
    return ReportExecutionItem.fromJson(data);
  }

  Future<List<ReportExecutionItem>> getExecutions([String? reportId]) async {
    final path = reportId != null ? '/reports/executions/?report_id=$reportId' : '/reports/executions/';
    final data = await _api.get(path) as List;
    return data.map((item) => ReportExecutionItem.fromJson(item as Map<String, dynamic>)).toList();
  }

  Future<Uint8List> downloadExecution(String executionId) async {
    return _api.download('/reports/executions/$executionId/download/');
  }

  Future<ReportExecutionItem> retryExecution(String executionId) async {
    final data = await _api.post('/reports/executions/$executionId/retry/') as Map<String, dynamic>;
    return ReportExecutionItem.fromJson(data);
  }
}
