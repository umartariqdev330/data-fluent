/// Shared form field validators.
abstract final class Validators {
  static String? required(String? value, [String field = 'This field']) =>
      (value == null || value.trim().isEmpty) ? '$field is required' : null;

  static String? email(String? value) {
    if (required(value, 'Email') case final error?) return error;
    return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value!.trim()) ? null : 'Enter a valid email address';
  }

  /// Mirrors the backend rules: at least 8 characters and not only digits.
  static String? password(String? value) {
    if (required(value, 'Password') case final error?) return error;
    if (value!.length < 8) return 'Use at least 8 characters';
    if (RegExp(r'^\d+$').hasMatch(value)) return "Password can't be only numbers";
    return null;
  }

  static String? port(String? value) {
    final port = int.tryParse(value ?? '');
    return (port == null || port < 1 || port > 65535) ? 'Enter a port between 1 and 65535' : null;
  }

  static String? host(String? value) {
    if (required(value, 'Host') case final error?) return error;
    return value!.contains('://') || value.contains('/') || value.contains(' ') || value.contains('@')
        ? 'Enter only the hostname or IP address'
        : null;
  }
}
