import '../models/user.dart';
import 'api_client.dart';

/// Thrown by [AuthService.login] when the account has two-factor sign-in on.
class TwoFactorRequired implements Exception {
  final String challenge;

  const TwoFactorRequired(this.challenge);
}

class TwoFactorSetup {
  final String secret;
  final String otpauthUrl;

  const TwoFactorSetup(this.secret, this.otpauthUrl);
}

class AuthService {
  final ApiClient _api = ApiClient.instance;

  Future<User> register({required String name, required String email, required String password}) =>
      _authenticate('/auth/register/', {'name': name, 'email': email, 'password': password});

  /// Signs in. Throws [TwoFactorRequired] when a code from the authenticator app is needed next.
  Future<User> login({required String email, required String password}) async {
    final data = await _api.post('/auth/login/', {'email': email, 'password': password}) as Map<String, dynamic>;
    if (data['two_factor_required'] == true) throw TwoFactorRequired(data['challenge'] as String);
    return _signedIn(data);
  }

  /// Second sign-in step: a 6-digit authenticator code or a recovery code.
  Future<User> verifyTwoFactor(String challenge, String code) =>
      _authenticate('/auth/2fa/verify/', {'challenge': challenge, 'code': code});

  Future<TwoFactorSetup> startTwoFactorSetup() async {
    final data = await _api.post('/auth/2fa/setup/') as Map<String, dynamic>;
    return TwoFactorSetup(data['secret'] as String, data['otpauth_url'] as String);
  }

  /// Turns two-factor sign-in on; returns the one-time recovery codes and the updated user.
  Future<(List<String>, User)> enableTwoFactor(String code) async {
    final data = await _api.post('/auth/2fa/enable/', {'code': code}) as Map<String, dynamic>;
    return (List<String>.from(data['recovery_codes'] as List), User.fromJson(data['user'] as Map<String, dynamic>));
  }

  Future<User> disableTwoFactor({required String password, required String code}) async {
    final data = await _api.post('/auth/2fa/disable/', {'password': password, 'code': code}) as Map<String, dynamic>;
    return User.fromJson(data['user'] as Map<String, dynamic>);
  }

  Future<List<String>> newRecoveryCodes(String code) async {
    final data = await _api.post('/auth/2fa/recovery-codes/', {'code': code}) as Map<String, dynamic>;
    return List<String>.from(data['recovery_codes'] as List);
  }

  /// Returns the signed-in user, or null when there is no valid stored session.
  Future<User?> restoreSession() async {
    await _api.loadToken();
    if (!_api.hasToken) return null;
    try {
      return User.fromJson(await _api.get('/auth/me/') as Map<String, dynamic>);
    } on ApiException {
      await _api.clearToken();
      return null;
    }
  }

  Future<User> me() async => User.fromJson(await _api.get('/auth/me/') as Map<String, dynamic>);

  Future<void> logout() async {
    try {
      await _api.post('/auth/logout/');
    } on ApiException {
      // The local session is cleared regardless.
    }
    await _api.clearToken();
  }

  /// Emails a 6-digit reset code. The server responds the same way for unknown emails.
  Future<String> requestPasswordReset(String email) async {
    final data = await _api.post('/auth/password-reset/', {'email': email}) as Map<String, dynamic>;
    return data['message'] as String;
  }

  Future<String> confirmPasswordReset({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    final data =
        await _api.post('/auth/password-reset/confirm/', {'email': email, 'code': code, 'new_password': newPassword})
            as Map<String, dynamic>;
    return data['message'] as String;
  }

  Future<User> _authenticate(String path, Map<String, dynamic> body) async =>
      _signedIn(await _api.post(path, body) as Map<String, dynamic>);

  Future<User> _signedIn(Map<String, dynamic> data) async {
    await _api.saveToken(data['token'] as String);
    return User.fromJson(data['user'] as Map<String, dynamic>);
  }
}
