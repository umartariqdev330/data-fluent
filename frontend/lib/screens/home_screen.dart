import 'package:flutter/material.dart';

import '../models/dashboard_overview.dart';
import '../models/db_connection.dart';
import '../services/dashboard_service.dart';
import '../state/workspace.dart';
import '../theme/app_theme.dart';
import '../widgets/app_logo.dart';
import '../widgets/page_layout.dart';
import '../widgets/pinned_dashboard.dart';
import '../widgets/settings_tiles.dart';
import '../widgets/stat_card.dart';
import 'app_shell.dart';
import 'connection_actions.dart';

/// Home: greeting with an "ask" bar, quick actions, a first-steps checklist,
/// summary numbers and the live charts pinned from chat answers.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _dashboardService = DashboardService();
  DashboardOverviewData? _overview;
  bool _loadingOverview = false;

  /// Bumped on pull-to-refresh so pinned charts reload too.
  int _pinsVersion = 0;

  @override
  void initState() {
    super.initState();
    _loadOverview();
  }

  Future<void> _loadOverview() async {
    if (!mounted) return;
    setState(() => _loadingOverview = true);
    try {
      final data = await _dashboardService.getOverview();
      if (mounted) setState(() => _overview = data);
    } catch (_) {
      // Graceful fallback to workspace data if backend endpoint is unavailable
    } finally {
      if (mounted) setState(() => _loadingOverview = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final workspace = WorkspaceScope.of(context);
    final shell = AppShell.of(context);

    return ListenableBuilder(
      listenable: shell.chat,
      builder: (context, _) {
        final connection = shell.chat.connection ?? (workspace.connections.isEmpty ? null : workspace.connections.first);

        return RefreshIndicator(
          onRefresh: () async {
            setState(() => _pinsVersion++);
            await Future.wait([workspace.refresh(), _loadOverview()]);
          },
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              _Header(activeConnection: connection),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 960),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(Space.lg, Space.xl, Space.lg, Space.xxl),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_loadingOverview && _overview == null) ...[
                          const LinearProgressIndicator(minHeight: 2),
                          const SizedBox(height: Space.md),
                        ],
                        const _QuickActions(),
                        const SizedBox(height: Space.xl),

                        // First steps for new users; hidden once they're all done.
                        if (workspace.loaded)
                          _GettingStarted(
                            hasDatabase: workspace.connections.isNotEmpty,
                            hasAsked: workspace.conversations.isNotEmpty,
                            hasPinned: (_overview?.pinnedCount ?? 0) > 0,
                          ),

                        _KpiOverview(workspace: workspace, overview: _overview),

                        // Charts pinned from chat answers, with live data
                        const SizedBox(height: Space.lg),
                        PinnedDashboard(key: ValueKey(_pinsVersion)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// HERO HEADER
// ---------------------------------------------------------------------------
class _Header extends StatelessWidget {
  final DbConnection? activeConnection;
  const _Header({this.activeConnection});

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  void _openChat(BuildContext context) {
    final shell = AppShell.of(context);
    if (activeConnection != null) {
      shell.chat.selectConnection(activeConnection!.id);
    }
    shell.openChat();
  }

  @override
  Widget build(BuildContext context) {
    final user = WorkspaceScope.of(context).user;
    final theme = Theme.of(context);
    final business = [user.businessName, user.industry].where((s) => s.isNotEmpty).join(' · ');
    final firstName = user.displayName.trim().split(RegExp(r'\s+')).first;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(36)),
      child: Container(
        decoration: const BoxDecoration(gradient: Brand.gradient),
        child: Stack(
          children: [
            const Positioned(top: -70, right: -50, child: _Circle(size: 220, alpha: 0.12)),
            const Positioned(bottom: -60, left: -30, child: _Circle(size: 140, alpha: 0.08)),
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.lg, Space.xl, Space.lg, Space.xl + 4),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 960),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const AppLogo(size: 38, showName: false, onBrand: true),
                          const SizedBox(width: Space.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${_greeting()},',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.85),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  firstName.isEmpty ? 'there' : firstName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Tooltip(
                            message: 'Settings',
                            child: GestureDetector(
                              onTap: () => AppShell.of(context).goTo(AppSection.settings),
                              child: Container(
                                padding: const EdgeInsets.all(2),
                                decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
                                child: UserAvatar(user: user, size: 40),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (business.isNotEmpty) ...[
                        const SizedBox(height: Space.md),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.2),
                              borderRadius: Radii.pill,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.storefront_rounded, size: 14, color: Colors.white),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    business,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: Space.xl),
                      const Text(
                        'What would you like to know today?',
                        style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: Space.md),
                      // Looks like a search bar; opens the chat.
                      Material(
                        color: theme.colorScheme.surface,
                        shape: RoundedRectangleBorder(borderRadius: Radii.large),
                        child: InkWell(
                          borderRadius: Radii.large,
                          onTap: () => _openChat(context),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.sm, Space.sm),
                            child: Row(
                              children: [
                                Icon(Icons.auto_awesome_rounded, color: theme.colorScheme.primary, size: 22),
                                const SizedBox(width: Space.md),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('Ask about your data…', style: theme.textTheme.titleSmall),
                                      const SizedBox(height: 1),
                                      Text(
                                        activeConnection != null
                                            ? 'Using ${activeConnection!.name}'
                                            : 'Connect your data to start',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall?.copyWith(color: AppColors.of(context).muted),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  width: 46,
                                  height: 46,
                                  decoration: BoxDecoration(
                                    gradient: Brand.gradient,
                                    borderRadius: Radii.medium,
                                    boxShadow: [
                                      BoxShadow(
                                        color: Brand.orange.withValues(alpha: 0.4),
                                        blurRadius: 10,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  child: const Icon(Icons.arrow_upward_rounded, color: Colors.white),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Circle extends StatelessWidget {
  final double size;
  final double alpha;

  const _Circle({required this.size, required this.alpha});

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: alpha)),
    ),
  );
}

// ---------------------------------------------------------------------------
// QUICK ACTIONS
// ---------------------------------------------------------------------------
class _QuickActions extends StatelessWidget {
  const _QuickActions();

  @override
  Widget build(BuildContext context) {
    final shell = AppShell.of(context);
    final actions = <(IconData, String, Color, VoidCallback)>[
      (Icons.add_comment_rounded, 'New chat', Brand.tiles[0], shell.openNewChat),
      (Icons.add_link_rounded, 'Add data', Brand.tiles[1], () => ConnectionActions.create(context)),
      (Icons.storage_rounded, 'My data', Brand.tiles[3], () => shell.goTo(AppSection.connections)),
      (Icons.event_note_rounded, 'Reports', Brand.tiles[2], () => shell.goTo(AppSection.reports)),
    ];
    return Row(
      children: [
        for (var i = 0; i < actions.length; i++) ...[
          if (i > 0) const SizedBox(width: Space.sm),
          Expanded(
            child: _QuickAction(icon: actions[i].$1, label: actions[i].$2, color: actions[i].$3, onTap: actions[i].$4),
          ),
        ],
      ],
    );
  }
}

class _QuickAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _QuickAction({required this.icon, required this.label, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final app = AppColors.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: Radii.large, boxShadow: app.cardShadow),
      child: Material(
        color: theme.colorScheme.surface,
        shape: RoundedRectangleBorder(borderRadius: Radii.large, side: BorderSide(color: app.border)),
        child: InkWell(
          borderRadius: Radii.large,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.md + 2, horizontal: Space.xs),
            child: Column(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: Radii.medium),
                  child: Icon(icon, color: color, size: 22),
                ),
                const SizedBox(height: Space.sm),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// SUMMARY NUMBERS
// ---------------------------------------------------------------------------
class _KpiOverview extends StatelessWidget {
  final Workspace workspace;
  final DashboardOverviewData? overview;

  const _KpiOverview({required this.workspace, this.overview});

  @override
  Widget build(BuildContext context) {
    final count = overview?.connectionsCount ?? workspace.connections.length;
    final healthy = overview?.verifiedConnections ?? workspace.activeCount;
    final tablesCount = overview?.totalTables ?? 0;
    final columnsCount = overview?.totalColumns ?? 0;

    final cards = [
      StatCard(
        icon: Icons.storage_rounded,
        label: 'Data sources',
        text: '$count',
        caption: count == 0
            ? 'Connect one to start'
            : healthy > 0
            ? '$healthy working'
            : 'Not tested yet',
        color: Brand.tiles[0],
      ),
      StatCard(
        icon: Icons.table_chart_rounded,
        label: 'Tables',
        text: '$tablesCount',
        caption: '$columnsCount columns available',
        color: Brand.tiles[1],
      ),
      StatCard(
        icon: Icons.forum_rounded,
        label: 'Questions this week',
        text: '${overview?.questionsThisWeek ?? 0}',
        caption: '${overview?.reportsRunThisWeek ?? 0} reports run',
        color: Brand.tiles[3],
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader('At a glance'),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < cards.length; i++) ...[
              if (i > 0) const SizedBox(width: Space.sm),
              Expanded(child: cards[i]),
            ],
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// GETTING STARTED CHECKLIST (new users)
// ---------------------------------------------------------------------------
class _GettingStarted extends StatelessWidget {
  final bool hasDatabase;
  final bool hasAsked;
  final bool hasPinned;

  const _GettingStarted({required this.hasDatabase, required this.hasAsked, required this.hasPinned});

  @override
  Widget build(BuildContext context) {
    if (hasDatabase && hasAsked && hasPinned) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final app = AppColors.of(context);
    final shell = AppShell.of(context);
    final done = [hasDatabase, hasAsked, hasPinned].where((d) => d).length;
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: Container(
        padding: const EdgeInsets.all(Space.lg),
        decoration: BoxDecoration(
          color: app.tint,
          borderRadius: Radii.large,
          border: Border.all(color: theme.colorScheme.primary.withValues(alpha: 0.25)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(gradient: Brand.gradient, borderRadius: Radii.medium),
                  child: const Icon(Icons.rocket_launch_rounded, color: Colors.white, size: 20),
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Get started with $appName', style: theme.textTheme.titleMedium),
                      Text('$done of 3 steps done', style: TextStyle(color: app.muted, fontSize: 12.5)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.md),
            ClipRRect(
              borderRadius: Radii.pill,
              child: LinearProgressIndicator(value: done / 3, minHeight: 8),
            ),
            const SizedBox(height: Space.xs),
            _Step(
              number: 1,
              done: hasDatabase,
              title: 'Connect your data',
              subtitle: 'A database (MySQL, PostgreSQL, SQL Server, MongoDB) or a CSV / Excel file.',
              action: 'Connect',
              onTap: () => ConnectionActions.create(context),
            ),
            _Step(
              number: 2,
              done: hasAsked,
              title: 'Ask your first question',
              subtitle: 'For example: "Top 10 products by sales this month".',
              action: 'Ask',
              onTap: hasDatabase ? shell.openChat : null,
            ),
            _Step(
              number: 3,
              done: hasPinned,
              title: 'Pin a chart to this dashboard',
              subtitle: 'On any answer, tap the pin to see it here with live data.',
            ),
          ],
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  final int number;
  final bool done;
  final String title;
  final String subtitle;
  final String? action;
  final VoidCallback? onTap;

  const _Step({
    required this.number,
    required this.done,
    required this.title,
    required this.subtitle,
    this.action,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final app = AppColors.of(context);
    final muted = app.muted;
    return Padding(
      padding: const EdgeInsets.only(top: Space.md),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: done ? app.success : theme.colorScheme.surface,
              border: done ? null : Border.all(color: theme.colorScheme.primary.withValues(alpha: 0.4), width: 1.5),
            ),
            child: done
                ? const Icon(Icons.check_rounded, color: Colors.white, size: 18)
                : Text('$number', style: TextStyle(color: theme.colorScheme.primary, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    decoration: done ? TextDecoration.lineThrough : null,
                    color: done ? muted : null,
                  ),
                ),
                if (!done) Text(subtitle, style: TextStyle(color: muted, fontSize: 12)),
              ],
            ),
          ),
          if (!done && action != null) ...[
            const SizedBox(width: Space.sm),
            FilledButton(
              onPressed: onTap,
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
              child: Text(action!),
            ),
          ],
        ],
      ),
    );
  }
}
