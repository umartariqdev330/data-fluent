import '../models/user.dart';
import 'api_client.dart';

class Session {
  final String id;
  final String device;
  final DateTime createdAt;
  final bool current;

  const Session({required this.id, required this.device, required this.createdAt, required this.current});

  factory Session.fromJson(Map<String, dynamic> json) => Session(
    id: json['_id'] as String,
    device: json['device'] as String,
    createdAt: DateTime.parse(json['created_at'] as String),
    current: json['current'] as bool,
  );
}

/// Non-secret app details from the server (shown in Settings).
class AppConfig {
  final String version;
  final String llmModel;
  final bool aiConfigured;
  final String supportEmail;

  const AppConfig({
    required this.version,
    required this.llmModel,
    required this.aiConfigured,
    required this.supportEmail,
  });

  factory AppConfig.fromJson(Map<String, dynamic> json) => AppConfig(
    version: json['version'] as String,
    llmModel: json['llm_model'] as String,
    aiConfigured: json['ai_configured'] as bool,
    supportEmail: (json['support_email'] as String?) ?? '',
  );
}

/// Profile, password, sessions and account actions for the signed-in user.
class AccountService {
  final ApiClient _api = ApiClient.instance;

  Future<User> updateProfile(ProfileInput input) async =>
      User.fromJson(await _api.patch('/auth/me/', input.toJson()) as Map<String, dynamic>);

  Future<void> changePassword({required String currentPassword, required String newPassword}) =>
      _api.post('/auth/change-password/', {'current_password': currentPassword, 'new_password': newPassword});

  Future<List<Session>> sessions() async {
    final data = await _api.get('/auth/sessions/') as List;
    return data.map((item) => Session.fromJson(item as Map<String, dynamic>)).toList();
  }

  Future<void> revokeSession(String id) => _api.delete('/auth/sessions/$id/');

  Future<void> revokeOtherSessions() => _api.delete('/auth/sessions/');

  /// Permanently deletes the account and everything in it.
  Future<void> deleteAccount(String password) async {
    await _api.delete('/auth/me/', {'password': password});
    await _api.clearToken();
  }

  Future<AppConfig> config() async => AppConfig.fromJson(await _api.get('/app/config/') as Map<String, dynamic>);

  Future<void> sendFeedback(String message) => _api.post('/app/feedback/', {'message': message});
}
