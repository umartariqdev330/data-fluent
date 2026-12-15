import '../models/db_connection.dart';
import 'api_client.dart';

class ConnectionTestResult {
  final bool ok;
  final String message;

  const ConnectionTestResult(this.ok, this.message);

  factory ConnectionTestResult.fromJson(Map<String, dynamic> json) =>
      ConnectionTestResult(json['ok'] as bool, json['message'] as String);
}

class ConnectionService {
  final ApiClient _api = ApiClient.instance;

  Future<List<DbConnection>> list() async {
    final data = await _api.get('/connections/') as List;
    return data.map((item) => DbConnection.fromJson(item as Map<String, dynamic>)).toList();
  }

  Future<DbConnection> get(String id) async =>
      DbConnection.fromJson(await _api.get('/connections/$id/') as Map<String, dynamic>);

  Future<DbConnection> create(ConnectionInput input) async =>
      DbConnection.fromJson(await _api.post('/connections/', input.toJson()) as Map<String, dynamic>);

  Future<DbConnection> update(String id, ConnectionInput input) async =>
      DbConnection.fromJson(await _api.patch('/connections/$id/', input.toJson()) as Map<String, dynamic>);

  Future<void> delete(String id) => _api.delete('/connections/$id/');

  Future<DbConnection> rename(String id, String name) async =>
      DbConnection.fromJson(await _api.patch('/connections/$id/', {'name': name}) as Map<String, dynamic>);

  /// Restricts the app to [tables]; an empty list means every table (including new ones).
  /// Also optionally saves [tableDescriptions] and [columnDescriptions].
  Future<DbConnection> updateTables(
    String id,
    List<String> tables, {
    Map<String, String>? tableDescriptions,
    Map<String, Map<String, String>>? columnDescriptions,
  }) async =>
      DbConnection.fromJson(await _api.patch('/connections/$id/', {
        'allowed_tables': tables,
        'table_descriptions': ?tableDescriptions,
        'column_descriptions': ?columnDescriptions,
      }) as Map<String, dynamic>);

  /// Tests credentials before they are saved.
  Future<ConnectionTestResult> testUnsaved(ConnectionInput input) async =>
      ConnectionTestResult.fromJson(await _api.post('/connections/test/', input.toJson()) as Map<String, dynamic>);

  Future<ConnectionTestResult> test(String id) async =>
      ConnectionTestResult.fromJson(await _api.post('/connections/$id/test/') as Map<String, dynamic>);

  Future<List<String>> databases(String id) async {
    final data = await _api.get('/connections/$id/databases/') as Map<String, dynamic>;
    return List<String>.from(data['databases'] as List);
  }

  /// Schema metadata: `tables` for SQL databases, `collections` for MongoDB.
  Future<Map<String, dynamic>> schema(String id) async =>
      await _api.get('/connections/$id/schema/') as Map<String, dynamic>;
}
