import 'package:datafluent/models/chat_message.dart';
import 'package:datafluent/models/conversation.dart';
import 'package:datafluent/models/dashboard_overview.dart';
import 'package:datafluent/models/db_connection.dart';
import 'package:datafluent/models/scheduled_report.dart';
import 'package:datafluent/models/user.dart';
import 'package:datafluent/state/chat_controller.dart';
import 'package:datafluent/state/workspace.dart';
import 'package:datafluent/theme/app_theme.dart';
import 'package:datafluent/utils/formatters.dart';
import 'package:datafluent/utils/validators.dart';
import 'package:datafluent/widgets/chat/message_bubble.dart';
import 'package:datafluent/widgets/floating_nav_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> replyJson({int rows = 2}) => {
  '_id': '6ad5ce6e3b44cbdcf25020c9',
  'role': 'assistant',
  'content': 'Top rated products.',
  'status': 'ok',
  'query': 'SELECT name, rating FROM products LIMIT 2',
  'result': {
    'columns': ['name', 'rating'],
    'rows': [
      for (var i = 0; i < rows; i++) ['Product $i', 4.5],
    ],
    'row_count': rows,
    'truncated': false,
  },
  'created_at': '2026-10-19T10:00:00Z',
};

Widget wrap(Widget child) => MaterialApp(
  theme: AppTheme.light(),
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

void main() {
  test('parses connections and conversations from the API', () {
    final connection = DbConnection.fromJson({
      '_id': 'a1',
      'name': 'Shop',
      'db_type': 'mongodb',
      'host': 'db.example.com',
      'port': 27017,
      'database_name': 'shop',
      'username': '',
      'has_password': false,
      'use_ssl': true,
      'use_srv': false,
      'auth_source': '',
      'last_tested_at': null,
      'last_test_ok': null,
    });
    expect(connection.dbType, DbType.mongodb);
    expect(connection.address, 'db.example.com:27017/shop');

    final conversation = Conversation.fromJson({
      '_id': 'c1',
      'title': 'Top products',
      'connection_id': null,
      'connection_name': 'Shop',
      'db_type': 'mysql',
      'created_at': '2026-10-19T10:00:00Z',
      'updated_at': '2026-10-19T10:00:00Z',
      'messages': [replyJson()],
    });
    expect(conversation.messages.single.result!.toRecords().first, {'name': 'Product 0', 'rating': 4.5});
  });

  test('validators mirror backend rules', () {
    expect(Validators.email('bad'), isNotNull);
    expect(Validators.email('a@b.co'), isNull);
    expect(Validators.port('70000'), isNotNull);
    expect(Validators.host('mongodb://x'), isNotNull);
    expect(Validators.password('short'), isNotNull);
    expect(Validators.password('12345678'), isNotNull);
    expect(Validators.password('Good-pass-1'), isNull);
  });

  test('timeAgo formats relative times', () {
    final now = DateTime(2026, 10, 19, 12);
    expect(timeAgo(now.subtract(const Duration(seconds: 20)), now: now), 'just now');
    expect(timeAgo(now.subtract(const Duration(hours: 3)), now: now), '3h ago');
  });

  test('suggestions only use real schema names', () {
    final chat = ChatController(
      Workspace(
        user: const User(id: 'u', email: 'a@b.co', name: 'A'),
      ),
    );
    expect(chat.suggestions, isNot(contains(contains('products'))));

    chat.schema = {
      'tables': [
        {
          'name': 'orders',
          'columns': [
            {'name': 'id', 'type': 'integer'},
            {'name': 'total', 'type': 'numeric'},
            {'name': 'created_at', 'type': 'timestamp'},
          ],
        },
      ],
    };
    expect(
      chat.suggestions,
      containsAll([
        'Show the top 10 orders by total',
        'Find the most recent orders by created_at',
        'Summarize total from orders by month',
      ]),
    );
  });

  testWidgets('assistant reply shows results as a table, JSON, and paginates', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 1600));
    await tester.pumpWidget(wrap(AssistantMessage(message: ChatMessage.fromJson(replyJson(rows: 30)))));

    expect(find.text('Top rated products.'), findsOneWidget);
    expect(find.text('Query result'), findsOneWidget);
    expect(find.text('30 rows'), findsOneWidget);
    expect(find.text('Product 0'), findsOneWidget);
    expect(find.text('1–25 of 30'), findsOneWidget);
    // The generated query is never shown in the app.
    expect(find.textContaining('SELECT'), findsNothing);

    await tester.tap(find.byTooltip('Next page'));
    await tester.pumpAndSettle();
    expect(find.text('Product 29'), findsOneWidget);

    await tester.tap(find.byTooltip('JSON view'));
    await tester.pumpAndSettle();
    expect(find.textContaining('"name": "Product 0"'), findsOneWidget);
  });

  testWidgets('error replies offer retry', (tester) async {
    var retried = false;
    final message = ChatMessage.fromJson({
      ...replyJson(),
      'status': 'error',
      'content': 'Could not reach the AI service.',
      'query': '',
      'result': null,
    });
    await tester.pumpWidget(wrap(AssistantMessage(message: message, onRetry: () => retried = true)));
    await tester.tap(find.text('Retry'));
    expect(retried, isTrue);
  });

  testWidgets('answers are labelled with the app name', (tester) async {
    await tester.pumpWidget(wrap(AssistantMessage(message: ChatMessage.fromJson(replyJson()))));
    expect(find.text('DataFluent'), findsWidgets);
    expect(find.text('Umar'), findsNothing);
    expect(find.text('Sara'), findsNothing);
  });

  testWidgets('floating nav bar selects side items and the centre chat button', (tester) async {
    int? selected;
    var center = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          bottomNavigationBar: FloatingNavBar(
            left: const [NavItem(Icons.home, Icons.home, 'Home'), NavItem(Icons.storage, Icons.storage, 'Connections')],
            right: const [
              NavItem(Icons.schedule, Icons.schedule, 'Reports'),
              NavItem(Icons.settings, Icons.settings, 'Settings'),
            ],
            selected: 0,
            centerSelected: false,
            centerLabel: 'Chat',
            onSelected: (i) => selected = i,
            onCenter: () => center = true,
          ),
        ),
      ),
    );
    await tester.tap(find.text('Reports'));
    expect(selected, 2);
    await tester.tap(find.byTooltip('Chat'));
    expect(center, isTrue);
  });

  test('connections carry table selection and schema limits', () {
    final base = {'_id': 'a1', 'name': 'Shop', 'db_type': 'mysql', 'host': 'h', 'port': 3306, 'database_name': 'shop'};
    final all = DbConnection.fromJson(base);
    expect(all.usesAllTables, isTrue);
    expect(all.limits.maxSchemaTables, 200);

    final some = DbConnection.fromJson({
      ...base,
      'allowed_tables': ['orders'],
      'max_schema_tables': 500,
      'max_prompt_tables': 10,
      'sample_size': 80,
    });
    expect(some.usesAllTables, isFalse);
    expect(some.limits.toJson(), {'max_schema_tables': 500, 'max_prompt_tables': 10, 'sample_size': 80});
  });

  test('chat only uses the tables the user selected', () {
    final schema = ChatController.onlySelected({
      'tables': [
        {'name': 'orders', 'selected': true, 'columns': []},
        {'name': 'salaries', 'selected': false, 'columns': []},
      ],
    });
    expect([for (final t in schema['tables'] as List) t['name']], ['orders']);
  });

  testWidgets('answers show summary, visuals, key findings and recommended actions', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 2400));
    final message = ChatMessage.fromJson({
      ...replyJson(rows: 3),
      'insights': {
        'summary': 'Three products, all well rated.',
        'key_findings': [
          {'title': 'Saw leads', 'detail': 'Saw is the top rated.'},
          'An older plain-text finding.',
        ],
        'recommended_actions': ['Promote the Saw.'],
        'source': 'ai',
      },
      'visuals': [
        {
          'type': 'bar',
          'title': 'Rating by Name',
          'labels': ['a', 'b'],
          'values': [4.5, 4.8],
          'value_label': 'Rating',
        },
        {
          'type': 'kpi',
          'title': 'At a glance',
          'items': [
            {'label': 'Records', 'value': 3},
          ],
        },
      ],
    });
    await tester.pumpWidget(wrap(AssistantMessage(message: message, onDownloadExcel: () async {})));
    await tester.pumpAndSettle();
    expect(find.text('Three products, all well rated.'), findsOneWidget);
    expect(find.text('Visualizations'), findsOneWidget);
    expect(find.text('Rating by Name'), findsOneWidget);
    expect(find.text('At a glance'), findsOneWidget);
    expect(find.text('Key findings'), findsOneWidget);
    expect(find.text('Saw leads'), findsOneWidget);
    expect(find.text('An older plain-text finding.'), findsOneWidget);
    expect(find.text('Recommended actions'), findsOneWidget);
    expect(find.text('Promote the Saw.'), findsOneWidget);
    expect(find.text('Export to Excel'), findsOneWidget);
    expect(find.text('3 rows'), findsOneWidget); // the table is always there
  });

  testWidgets('generated query is hidden unless the user turns it on', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 1600));
    await tester.pumpWidget(wrap(AssistantMessage(message: ChatMessage.fromJson(replyJson()))));
    expect(find.text('Generated Query'), findsNothing);
  });

  testWidgets('answer toolbar offers rating and reuse actions', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 1600));
    String? rated;
    var pinned = false;
    await tester.pumpWidget(
      wrap(
        AssistantMessage(
          message: ChatMessage.fromJson(replyJson()),
          actions: AnswerActions(onRate: (v) => rated = v, onPin: () => pinned = true),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Good answer'));
    expect(rated, 'up');
    await tester.tap(find.byTooltip('More actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pin to dashboard'));
    await tester.pumpAndSettle();
    expect(pinned, isTrue);
  });

  testWidgets('collapsible query panel starts collapsed and expands on tap', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 1600));
    await tester.pumpWidget(wrap(AssistantMessage(message: ChatMessage.fromJson(replyJson()), showQuery: true)));

    // Initially collapsed
    expect(find.text('Generated Query'), findsOneWidget);
    expect(find.textContaining('SELECT name, rating FROM products'), findsNothing);

    // Tap to expand
    await tester.tap(find.text('Generated Query'));
    await tester.pumpAndSettle();
    expect(find.textContaining('SELECT name, rating FROM products'), findsOneWidget);

    // Tap again to collapse
    await tester.tap(find.text('Generated Query'));
    await tester.pumpAndSettle();
    expect(find.textContaining('SELECT name, rating FROM products'), findsNothing);
  });

  testWidgets('error replies with suggestions render formatted correction card', (tester) async {
    final message = ChatMessage.fromJson({
      ...replyJson(),
      'status': 'error',
      'content': 'Table "ordrs" was not found in schema. 💡 Suggestion: Did you mean "orders"?',
      'query': '',
      'result': null,
    });
    await tester.pumpWidget(wrap(AssistantMessage(message: message)));
    expect(find.text('Suggested Correction:\nDid you mean "orders"?'), findsOneWidget);
  });

  test('parses dashboard overview and table summaries', () {
    final overview = DashboardOverviewData.fromJson({
      'connections_count': 2,
      'verified_connections': 2,
      'total_tables': 5,
      'total_columns': 22,
      'tables': [
        {
          'connection_id': 'conn1',
          'connection_name': 'Shop MySQL',
          'db_type': 'mysql',
          'name': 'orders',
          'column_count': 4,
          'row_count': 1200,
          'primary_keys': ['id'],
          'numeric_columns': ['amount'],
          'date_columns': ['order_date'],
          'columns': [
            {'name': 'id', 'type': 'integer', 'primary_key': true},
            {'name': 'amount', 'type': 'numeric'},
          ],
        }
      ],
      'scheduled_reports_count': 1,
      'recent_conversations': [],
    });

    expect(overview.connectionsCount, 2);
    expect(overview.totalTables, 5);
    expect(overview.tables.single.name, 'orders');
    expect(overview.tables.single.rowCount, 1200);
  });

  test('parses scheduled reports', () {
    final report = ScheduledReport.fromJson({
      '_id': 'r1',
      'name': 'Weekly Revenue',
      'connection_id': 'conn1',
      'connection_name': 'Shop DB',
      'db_type': 'postgresql',
      'query': 'SELECT sum(amount) FROM orders',
      'frequency': 'weekly',
      'output_format': 'csv',
      'is_enabled': true,
      'created_at': '2026-10-19T10:00:00Z',
    });
    expect(report.name, 'Weekly Revenue');
    expect(report.frequency, 'weekly');
    expect(report.isEnabled, isTrue);
    expect(report.title, 'Weekly Revenue');
    expect(report.prompt, 'SELECT sum(amount) FROM orders');
    expect(report.format, 'csv');
  });

  test('parses scheduled reports with user aliases', () {
    final report = ScheduledReport.fromJson({
      '_id': 'r2',
      'title': 'Monthly Sales',
      'connection_id': 'conn2',
      'connection_name': 'Shop DB',
      'db_type': 'postgresql',
      'prompt': 'Show monthly sales',
      'frequency': 'monthly',
      'delivery_time': '10:00',
      'format': 'pdf',
      'is_enabled': true,
      'created_at': '2026-10-19T10:00:00Z',
    });
    expect(report.title, 'Monthly Sales');
    expect(report.name, 'Monthly Sales');
    expect(report.prompt, 'Show monthly sales');
    expect(report.query, 'Show monthly sales');
    expect(report.deliveryTime, '10:00');
    expect(report.format, 'pdf');
  });
}
