import 'package:flutter/material.dart';

import '../../services/workspace_services.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/async_body.dart';
import '../../widgets/page_layout.dart';
import '../../widgets/stat_card.dart';

/// Admin panel (staff only): users, activity, answer quality and AI cost. No questions or data are shown.
class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  final _service = AdminService();
  late Future<Map<String, dynamic>> _overview = _service.overview();

  void _reload() => setState(() => _overview = _service.overview());

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Admin panel'),
          bottom: const TabBar(tabs: [Tab(text: 'Overview'), Tab(text: 'Users'), Tab(text: 'Feedback')]),
        ),
        body: TabBarView(
          children: [
            AsyncBody<Map<String, dynamic>>(
              future: _overview,
              onRetry: _reload,
              maxWidth: 1000,
              builder: (context, data) => _Overview(data: data, onRefresh: () async => _reload()),
            ),
            const _Users(),
            const _Feedback(),
          ],
        ),
      ),
    );
  }
}

class _Overview extends StatelessWidget {
  final Map<String, dynamic> data;
  final Future<void> Function() onRefresh;

  const _Overview({required this.data, required this.onRefresh});

  int _int(String key) => (data[key] as num?)?.toInt() ?? 0;

  @override
  Widget build(BuildContext context) {
    final ai = (data['ai_30d'] as Map?) ?? const {};
    final cost = (ai['cost_usd'] as num?)?.toDouble() ?? 0;
    final tokens = ((ai['input_tokens'] as num?) ?? 0) + ((ai['output_tokens'] as num?) ?? 0);
    final daily = (data['daily_questions'] as List?) ?? const [];
    final answers = _int('answers_7d');
    final errorRate = answers == 0 ? 0 : (_int('errors_7d') * 100 / answers).round();
    return PageBody(
      maxWidth: 1000,
      onRefresh: onRefresh,
      children: [
        ResponsiveGrid(
          minItemWidth: 200,
          maxColumns: 4,
          children: [
            StatCard(icon: Icons.people_outline, label: 'Users', value: _int('users_total'),
                caption: '+${_int('users_new_7d')} this week'),
            StatCard(icon: Icons.bolt_outlined, label: 'Active (24h)', value: _int('active_users_24h'),
                caption: '${_int('active_users_7d')} in 7 days'),
            StatCard(icon: Icons.chat_bubble_outline, label: 'Questions (24h)', value: _int('questions_24h'),
                caption: '${_int('questions_7d')} in 7 days'),
            StatCard(icon: Icons.storage_outlined, label: 'Databases', value: _int('connections_total')),
            StatCard(icon: Icons.error_outline, label: 'Failed answers (7d)', value: _int('errors_7d'),
                caption: '$errorRate% of $answers answers'),
            StatCard(icon: Icons.thumb_up_alt_outlined, label: '👍 (30d)', value: _int('thumbs_up_30d')),
            StatCard(icon: Icons.thumb_down_alt_outlined, label: '👎 (30d)', value: _int('thumbs_down_30d')),
            StatCard(
              icon: Icons.payments_outlined,
              label: 'AI cost (30d)',
              text: '\$${cost.toStringAsFixed(cost < 1 ? 4 : 2)}',
              caption: '$tokens tokens',
            ),
          ],
        ),
        const SectionHeader('Questions per day (14 days)'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(Space.lg),
            child: Column(
              children: [
                for (final day in daily)
                  _BarRow(
                    label: shortDate(DateTime.parse(day['date'] as String)),
                    value: (day['count'] as num).toInt(),
                    max: daily.fold<int>(1, (m, d) => (d['count'] as num).toInt() > m ? (d['count'] as num).toInt() : m),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _BarRow extends StatelessWidget {
  final String label;
  final int value;
  final int max;

  const _BarRow({required this.label, required this.value, required this.max});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        SizedBox(width: 72, child: Text(label, style: TextStyle(fontSize: 12, color: AppColors.of(context).muted))),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(value: max == 0 ? 0 : value / max, minHeight: 10),
          ),
        ),
        SizedBox(width: 40, child: Text('$value', textAlign: TextAlign.right)),
      ],
    ),
  );
}

class _Users extends StatefulWidget {
  const _Users();

  @override
  State<_Users> createState() => _UsersState();
}

class _UsersState extends State<_Users> {
  final _service = AdminService();
  final _search = TextEditingController();
  late Future<List<Map<String, dynamic>>> _users = _service.users();

  void _reload() => setState(() => _users = _service.users(_search.text.trim()));

  Future<void> _update(Map<String, dynamic> user, String field, bool value) async {
    if (await runWithToast(context, () => _service.updateUser(user['_id'] as String, {field: value}), 'Updated')) {
      _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(Space.lg),
          child: TextField(
            controller: _search,
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search by email or name'),
            onSubmitted: (_) => _reload(),
          ),
        ),
        Expanded(
          child: AsyncBody<List<Map<String, dynamic>>>(
            future: _users,
            onRetry: _reload,
            maxWidth: 1000,
            builder: (context, users) => PageBody(
              maxWidth: 1000,
              children: [
                for (final user in users)
                  Card(
                    margin: const EdgeInsets.only(bottom: Space.sm),
                    child: ExpansionTile(
                      leading: Icon(
                        user['is_staff'] == true ? Icons.admin_panel_settings_outlined : Icons.person_outline,
                        color: user['is_active'] == true ? null : Theme.of(context).colorScheme.error,
                      ),
                      title: Text('${user['name'] ?? ''}'.isEmpty ? '${user['email']}' : '${user['name']}'),
                      subtitle: Text(
                        '${user['email']} · ${user['questions_30d']} questions · \$${(user['cost_30d'] as num).toStringAsFixed(4)} (30d)',
                      ),
                      children: [
                        SwitchListTile(
                          title: const Text('Active'),
                          subtitle: const Text('Inactive accounts are signed out and can\'t sign in'),
                          value: user['is_active'] == true,
                          onChanged: (v) => _update(user, 'is_active', v),
                        ),
                        SwitchListTile(
                          title: const Text('Admin'),
                          value: user['is_staff'] == true,
                          onChanged: (v) => _update(user, 'is_staff', v),
                        ),
                        ListTile(
                          dense: true,
                          title: Text(
                            '${user['connections']} databases · 2FA ${user['two_factor_enabled'] == true ? 'on' : 'off'}'
                            '${user['business_name'] != null && '${user['business_name']}'.isNotEmpty ? ' · ${user['business_name']}' : ''}',
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Feedback extends StatefulWidget {
  const _Feedback();

  @override
  State<_Feedback> createState() => _FeedbackState();
}

class _FeedbackState extends State<_Feedback> {
  final _service = AdminService();
  late Future<List<Map<String, dynamic>>> _items = _service.feedback();

  @override
  Widget build(BuildContext context) {
    return AsyncBody<List<Map<String, dynamic>>>(
      future: _items,
      onRetry: () => setState(() => _items = _service.feedback()),
      builder: (context, items) => PageBody(
        maxWidth: 820,
        children: [
          if (items.isEmpty) const ListTile(title: Text('No 👎 ratings yet')),
          for (final item in items)
            Card(
              margin: const EdgeInsets.only(bottom: Space.sm),
              child: ListTile(
                leading: const Icon(Icons.thumb_down_alt_outlined),
                title: Text('${item['comment']}'.isEmpty ? '(no comment)' : '${item['comment']}'),
                subtitle: Text(
                  '${item['user_email']} · ${item['database']} (${item['db_type']}) · '
                  '${timeAgo(DateTime.parse(item['created_at'] as String))}',
                ),
              ),
            ),
        ],
      ),
    );
  }
}
