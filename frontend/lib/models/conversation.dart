import 'chat_message.dart';
import 'db_connection.dart';

class Conversation {
  final String id;
  final String title;
  final String? connectionId;
  final String connectionName;
  final DbType dbType;
  final DateTime updatedAt;
  final List<ChatMessage> messages;

  const Conversation({
    required this.id,
    required this.title,
    required this.connectionId,
    required this.connectionName,
    required this.dbType,
    required this.updatedAt,
    this.messages = const [],
  });

  factory Conversation.fromJson(Map<String, dynamic> json) => Conversation(
    id: json['_id'] as String,
    title: json['title'] as String,
    connectionId: json['connection_id'] as String?,
    connectionName: json['connection_name'] as String,
    dbType: DbType.fromValue(json['db_type'] as String),
    updatedAt: DateTime.parse(json['updated_at'] as String),
    messages: ((json['messages'] as List?) ?? []).map((m) => ChatMessage.fromJson(m as Map<String, dynamic>)).toList(),
  );
}
