import '../models/dashboard_overview.dart';
import 'api_client.dart';

class DashboardService {
  final ApiClient _api = ApiClient.instance;

  Future<DashboardOverviewData> getOverview() async {
    final data = await _api.get('/dashboard/overview/') as Map<String, dynamic>;
    return DashboardOverviewData.fromJson(data);
  }
}
