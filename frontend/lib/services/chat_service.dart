import 'dart:typed_data';

import '../models/chat_message.dart';
import '../models/conversation.dart';
import 'api_client.dart';

class ChatReply {
  final Conversation conversation;
  final ChatMessage userMessage;
  final ChatMessage reply;

  const ChatReply(this.conversation, this.userMessage, this.reply);
}

class ChatService {
  final ApiClient _api = ApiClient.instance;

  Future<ChatReply> send({
    required String connectionId,
    String? conversationId,
    required String message,
    bool aiInsights = false,
    String language = 'en',
  }) async {
    final body = <String, dynamic>{
      'connection_id': connectionId,
      'conversation_id': conversationId,
      'message': message,
      'ai_insights': aiInsights,
      'language': language,
    };

    final data = await _api.post('/chat/messages/', body) as Map<String, dynamic>;
    return ChatReply(
      Conversation.fromJson(data['conversation'] as Map<String, dynamic>),
      ChatMessage.fromJson(data['user_message'] as Map<String, dynamic>),
      ChatMessage.fromJson(data['reply'] as Map<String, dynamic>),
    );
  }

  Future<List<Conversation>> conversations() async {
    final data = await _api.get('/chat/conversations/') as List;
    return data.map((item) => Conversation.fromJson(item as Map<String, dynamic>)).toList();
  }

  Future<Conversation> conversation(String id) async =>
      Conversation.fromJson(await _api.get('/chat/conversations/$id/') as Map<String, dynamic>);

  Future<void> deleteConversation(String id) => _api.delete('/chat/conversations/$id/');

  /// The branded Excel report for one answer.
  Future<Uint8List> exportExcel(String messageId) => _api.download('/chat/messages/$messageId/export/');

  /// The branded PDF report for one answer.
  Future<Uint8List> exportPdf(String messageId) => _api.download('/chat/messages/$messageId/export/?type=pdf');

  /// Rates an answer: "up", "down", or "" to clear.
  Future<void> rate(String messageId, String value, {String comment = ''}) =>
      _api.post('/chat/messages/$messageId/feedback/', {'value': value, 'comment': comment});
}
