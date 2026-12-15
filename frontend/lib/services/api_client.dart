import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

/// Error with a user-friendly message, built from the backend's `{"error", "details"}` body.
class ApiException implements Exception {
  final String message;
  final int? statusCode;

  const ApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

/// Single place for HTTP calls, the auth token and error handling. Holds no other secrets.
class ApiClient {
  ApiClient._();
  static final ApiClient instance = ApiClient._();

  /// Override with `--dart-define=API_BASE_URL=...` (Android emulator: http://10.0.2.2:8000/api).
  static const String baseUrl = String.fromEnvironment('API_BASE_URL', defaultValue: 'http://127.0.0.1:8000/api');
  static const _tokenKey = 'auth_token';
  static const _timeout = Duration(seconds: 120); // LLM-backed requests can take a while

  final _storage = const FlutterSecureStorage();
  final _http = http.Client();
  String? _token;

  /// Called when the server rejects the token, so the app can return to the login screen.
  void Function()? onUnauthorized;

  bool get hasToken => _token != null;

  Future<void> loadToken() async => _token = await _storage.read(key: _tokenKey);

  Future<void> saveToken(String token) async {
    _token = token;
    await _storage.write(key: _tokenKey, value: token);
  }

  Future<void> clearToken() async {
    _token = null;
    await _storage.delete(key: _tokenKey);
  }

  Future<dynamic> get(String path) => _send('GET', path);
  Future<dynamic> post(String path, [Map<String, dynamic>? body]) => _send('POST', path, body);
  Future<dynamic> patch(String path, Map<String, dynamic> body) => _send('PATCH', path, body);
  Future<dynamic> delete(String path, [Map<String, dynamic>? body]) => _send('DELETE', path, body);

  /// Downloads a file (e.g. an Excel report) with the same auth and error handling.
  Future<Uint8List> download(String path) async => (await _request('GET', path)).bodyBytes;

  /// Uploads one file as multipart form data (field `file`), with extra text [fields].
  Future<dynamic> upload(String path, String fileName, Uint8List bytes, {Map<String, String> fields = const {}}) async {
    final request = http.MultipartRequest('POST', Uri.parse('$baseUrl$path'))
      ..headers['Accept'] = 'application/json'
      ..fields.addAll(fields)
      ..files.add(http.MultipartFile.fromBytes('file', bytes, filename: fileName));
    if (_token != null) request.headers['Authorization'] = 'Bearer $_token';
    final response = await _complete(request, const Duration(minutes: 3));
    return response.body.isEmpty ? null : _decode(response.body);
  }

  Future<dynamic> _send(String method, String path, [Map<String, dynamic>? body]) async {
    final response = await _request(method, path, body);
    return response.body.isEmpty ? null : _decode(response.body);
  }

  Future<http.Response> _request(String method, String path, [Map<String, dynamic>? body]) async {
    final request = http.Request(method, Uri.parse('$baseUrl$path'))
      ..headers['Content-Type'] = 'application/json'
      ..headers['Accept'] = 'application/json, */*';
    if (_token != null) request.headers['Authorization'] = 'Bearer $_token';
    if (body != null) request.body = jsonEncode(body);
    return _complete(request, _timeout);
  }

  Future<http.Response> _complete(http.BaseRequest request, Duration timeout) async {
    final http.Response response;
    try {
      response = await http.Response.fromStream(await _http.send(request).timeout(timeout));
    } on TimeoutException {
      throw const ApiException('The server took too long to respond. Please try again.');
    } catch (_) {
      throw const ApiException('Could not reach the server. Check your connection and the API URL.');
    }
    if (response.statusCode >= 200 && response.statusCode < 300) return response;

    if (response.statusCode == 401 && _token != null) {
      await clearToken();
      onUnauthorized?.call();
    }
    final data = response.body.isEmpty ? null : _decode(response.body);
    throw ApiException(_errorMessage(data, response.statusCode), statusCode: response.statusCode);
  }

  dynamic _decode(String body) {
    try {
      return jsonDecode(body);
    } on FormatException {
      return null;
    }
  }

  String _errorMessage(dynamic data, int statusCode) {
    if (data is! Map) return 'Request failed ($statusCode).';
    final details = data['details'];
    if (details is Map && details.isNotEmpty) {
      // Show field errors as "field: message" lines.
      return details.entries
          .map((e) {
            final value = e.value is List ? (e.value as List).join(' ') : '${e.value}';
            return e.key == 'non_field_errors' ? value : '${e.key}: $value';
          })
          .join('\n');
    }
    return (data['error'] as String?) ?? 'Request failed ($statusCode).';
  }
}
