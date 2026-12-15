import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../widgets/app_logo.dart';
import '../../widgets/page_layout.dart';

/// Short answers to common questions.
class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  static List<(String, String)> get _faq => [
    (
      'How do I connect a database?',
      'Go to Connections and tap "Connect database". Choose MySQL, SQL Server, PostgreSQL or MongoDB, enter the '
          'host, port, database name and a read-only user, tap "Test connection", then save.',
    ),
    (
      'Why does the connection test fail?',
      'Check the host and port, the username and password, and that the database accepts connections from the '
          '$appName server (firewall or cloud IP allow-list). Local or private addresses must be allowed by the server.',
    ),
    (
      'Can I limit which tables $appName uses?',
      'Yes. Open the connection and tap "Choose tables". $appName only uses the tables you select; the others are '
          'hidden from the AI and can\'t be queried.',
    ),
    (
      'Can $appName change my data?',
      'No. Every generated query is checked and must be read-only before it runs. We also recommend connecting '
          'with a read-only database user.',
    ),
    (
      'What does the AI see?',
      'Your question and the names and types of the tables and columns you allowed. With AI insights on, it also '
          'sees a statistical summary of results, never the raw rows. Turn it on or off in Settings > AI insights.',
    ),
    (
      'How do I export results?',
      'Under any answer with results, tap "Download Excel" to get a branded report with the data and charts.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Help center')),
      body: PageBody(
        maxWidth: 720,
        children: [
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final (question, answer) in _faq)
                  ExpansionTile(
                    shape: const Border(),
                    title: Text(question, style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
                    childrenPadding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.lg),
                    expandedAlignment: Alignment.centerLeft,
                    children: [Text(answer, style: theme.textTheme.bodyMedium?.copyWith(height: 1.5))],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
