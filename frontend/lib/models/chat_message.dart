import 'insights.dart';

enum MessageStatus { ok, clarification, error }

class QueryResult {
  final List<String> columns;
  final List<List<dynamic>> rows;
  final int rowCount;
  final bool truncated;

  const QueryResult({required this.columns, required this.rows, required this.rowCount, required this.truncated});

  factory QueryResult.fromJson(Map<String, dynamic> json) => QueryResult(
    columns: List<String>.from(json['columns'] as List),
    rows: (json['rows'] as List).map((row) => List<dynamic>.from(row as List)).toList(),
    rowCount: json['row_count'] as int,
    truncated: (json['truncated'] as bool?) ?? false,
  );

  /// Rows as JSON objects keyed by column name (used by the JSON view).
  List<Map<String, dynamic>> toRecords() =>
      rows.map((row) => {for (var i = 0; i < columns.length; i++) columns[i]: row[i]}).toList();
}

class ChatMessage {
  final String id;
  final bool isUser;
  final String content;
  final MessageStatus status;
  final String query;
  final QueryResult? result;
  final ResultInsights? insights;
  final List<ChartSpec> visuals;

  /// The user's rating of an answer: "up", "down" or "".
  final String feedback;
  final DateTime createdAt;

  const ChatMessage({
    required this.id,
    required this.isUser,
    required this.content,
    required this.status,
    required this.query,
    required this.result,
    this.insights,
    this.visuals = const [],
    this.feedback = '',
    required this.createdAt,
  });

  ChatMessage withFeedback(String value) => ChatMessage(
    id: id,
    isUser: isUser,
    content: content,
    status: status,
    query: query,
    result: result,
    insights: insights,
    visuals: visuals,
    feedback: value,
    createdAt: createdAt,
  );

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
    id: json['_id'] as String,
    isUser: json['role'] == 'user',
    content: json['content'] as String,
    status: MessageStatus.values.byName((json['status'] as String?) ?? 'ok'),
    query: (json['query'] as String?) ?? '',
    result: json['result'] == null ? null : QueryResult.fromJson(json['result'] as Map<String, dynamic>),
    insights: json['insights'] == null ? null : ResultInsights.fromJson(json['insights'] as Map<String, dynamic>),
    visuals: [for (final v in (json['visuals'] as List?) ?? const []) ChartSpec.fromJson(v as Map<String, dynamic>)],
    feedback: (json['feedback'] as String?) ?? '',
    createdAt: DateTime.parse(json['created_at'] as String),
  );
}
