import 'dart:typed_data';

import '../models/db_connection.dart';
import '../models/workspace_models.dart';
import 'api_client.dart';

class TeamService {
  final ApiClient _api = ApiClient.instance;

  Future<TeamOverview> overview() async => TeamOverview.fromJson(await _api.get('/team/') as Map<String, dynamic>);

  Future<void> invite(String email, String role) => _api.post('/team/', {'email': email, 'role': role});

  Future<void> changeRole(String id, String role) => _api.patch('/team/$id/', {'role': role});

  /// The owner removes someone, or a member leaves a team.
  Future<void> remove(String id) => _api.delete('/team/$id/');

  Future<void> accept(String id) => _api.post('/team/$id/accept/');

  Future<void> decline(String id) => _api.post('/team/$id/decline/');
}

class PinService {
  final ApiClient _api = ApiClient.instance;

  Future<List<PinnedChart>> list({bool refresh = false}) async => [
    for (final item in await _api.get('/dashboard/pins/${refresh ? '?refresh=1' : ''}') as List)
      PinnedChart.fromJson(item as Map<String, dynamic>),
  ];

  Future<void> pin(String messageId, {int chartIndex = 0, String title = ''}) =>
      _api.post('/dashboard/pins/', {'message_id': messageId, 'chart_index': chartIndex, 'title': title});

  Future<void> move(String id, int position) => _api.patch('/dashboard/pins/$id/', {'position': position});

  Future<void> unpin(String id) => _api.delete('/dashboard/pins/$id/');
}

class ShareService {
  final ApiClient _api = ApiClient.instance;

  Future<ShareLink> create(String messageId, {String format = 'pdf', int days = 7}) async => ShareLink.fromJson(
    await _api.post('/chat/messages/$messageId/share/', {'format': format, 'days': days}) as Map<String, dynamic>,
  );

  Future<List<ShareLink>> list() async =>
      [for (final item in await _api.get('/chat/share-links/') as List) ShareLink.fromJson(item as Map<String, dynamic>)];

  Future<void> revoke(String id) => _api.delete('/chat/share-links/$id/');
}

class UsageService {
  final ApiClient _api = ApiClient.instance;

  Future<UsageReport> mine({int days = 30}) async =>
      UsageReport.fromJson(await _api.get('/app/usage/?days=$days') as Map<String, dynamic>);
}

/// Admin panel (staff accounts only).
class AdminService {
  final ApiClient _api = ApiClient.instance;

  Future<Map<String, dynamic>> overview() async => await _api.get('/admin-panel/overview/') as Map<String, dynamic>;

  Future<List<Map<String, dynamic>>> users([String search = '']) async => [
    for (final item in await _api.get('/admin-panel/users/?search=${Uri.encodeQueryComponent(search)}') as List)
      item as Map<String, dynamic>,
  ];

  Future<void> updateUser(String id, Map<String, dynamic> body) => _api.patch('/admin-panel/users/$id/', body);

  Future<List<Map<String, dynamic>>> feedback() async =>
      [for (final item in await _api.get('/admin-panel/feedback/') as List) item as Map<String, dynamic>];
}

/// Uploads a CSV/Excel file as a data source.
class FileUploadService {
  final ApiClient _api = ApiClient.instance;

  Future<(DbConnection, List<Map<String, dynamic>>)> upload(String fileName, Uint8List bytes, {String name = ''}) async {
    final data = await _api.upload('/connections/upload/', fileName, bytes, fields: {'name': name})
        as Map<String, dynamic>;
    return (
      DbConnection.fromJson(data['connection'] as Map<String, dynamic>),
      [for (final t in data['tables'] as List) t as Map<String, dynamic>],
    );
  }
}
