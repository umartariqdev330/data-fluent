import 'package:flutter/material.dart';

import '../models/user.dart';
import '../services/auth_service.dart';
import '../state/chat_controller.dart';
import '../state/workspace.dart';
import '../theme/app_theme.dart';
import '../widgets/app_logo.dart';
import '../widgets/floating_nav_bar.dart';
import '../widgets/user_menu.dart';
import 'auth/login_screen.dart';
import 'chat_screen.dart';
import 'connections_screen.dart';
import 'home_screen.dart';
import 'reports_screen.dart';
import 'settings_screen.dart';

void openApp(BuildContext context, User user) {
  Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => AppShell(user: user)), (_) => false);
}

Future<void> logOut(BuildContext context) async {
  final navigator = Navigator.of(context);
  await AuthService().logout();
  navigator.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
}

/// Pushes a full-screen page that keeps access to the workspace and the shell's navigation.
Future<T?> pushPage<T>(BuildContext context, Widget page) {
  final shell = AppShell.of(context);
  return Navigator.push<T>(
    context,
    MaterialPageRoute(
      builder: (_) => _ShellScope(shell: shell, child: page),
    ),
  );
}

/// Like [pushPage], but replaces the current page.
Future<T?> replacePage<T>(BuildContext context, Widget page) {
  final shell = AppShell.of(context);
  return Navigator.pushReplacement<T, void>(
    context,
    MaterialPageRoute(
      builder: (_) => _ShellScope(shell: shell, child: page),
    ),
  );
}

/// Exposes the shell (and its workspace) to its tabs and to pages pushed on top of it.
class _ShellScope extends StatelessWidget {
  final AppShellState shell;
  final Widget child;

  const _ShellScope({required this.shell, required this.child});

  @override
  Widget build(BuildContext context) => _ShellRef(
    shell: shell,
    child: WorkspaceScope(workspace: shell.workspace, child: child),
  );
}

class _ShellRef extends InheritedWidget {
  final AppShellState shell;

  const _ShellRef({required this.shell, required super.child});

  @override
  bool updateShouldNotify(_ShellRef oldWidget) => false;
}

enum AppSection {
  dashboard('Home', Icons.grid_view_outlined, Icons.grid_view_rounded),
  connections('My data', Icons.storage_outlined, Icons.storage),
  reports('Reports', Icons.schedule_outlined, Icons.schedule_rounded),
  chat('Chat', Icons.auto_awesome_outlined, Icons.auto_awesome),
  settings('Settings', Icons.settings_outlined, Icons.settings);

  final String label;
  final IconData icon;
  final IconData selectedIcon;

  const AppSection(this.label, this.icon, this.selectedIcon);
}

/// Top-level navigation: a collapsible sidebar on wide screens, a bottom bar on phones.
class AppShell extends StatefulWidget {
  final User user;

  const AppShell({super.key, required this.user});

  static AppShellState of(BuildContext context) => context.getInheritedWidgetOfExactType<_ShellRef>()!.shell;

  @override
  State<AppShell> createState() => AppShellState();
}

class AppShellState extends State<AppShell> {
  late final Workspace workspace = Workspace(user: widget.user);
  late final ChatController chat = ChatController(workspace);
  AppSection _section = AppSection.dashboard;
  bool _sidebarExpanded = true;

  @override
  void initState() {
    super.initState();
    workspace.addListener(_ensureChatConnection);
    workspace.refresh();
  }

  @override
  void dispose() {
    workspace.removeListener(_ensureChatConnection);
    chat.dispose();
    workspace.dispose();
    super.dispose();
  }

  /// Keeps a database selected in the chat so it is ready to use (e.g. after the first one is added).
  void _ensureChatConnection() {
    if (chat.connectionId == null && chat.conversationId == null && workspace.connections.isNotEmpty) {
      chat.selectConnection(workspace.connections.first.id);
    }
  }

  void goTo(AppSection section) => setState(() => _section = section);

  /// Opens the chat on a connection (new conversation) or on an existing conversation.
  void openChat({String? connectionId, String? conversationId}) {
    if (conversationId != null) {
      chat.openConversation(conversationId);
    } else if (connectionId != null) {
      chat.selectConnection(connectionId);
    }
    goTo(AppSection.chat);
  }

  void openNewChat() {
    chat.newChat();
    goTo(AppSection.chat);
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 840;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;

    final pages = IndexedStack(
      index: _section.index,
      children: [
        const HomeScreen(),
        const ConnectionsScreen(),
        const ReportsScreen(),
        ChatScreen(controller: chat),
        const SettingsScreen(),
      ],
    );

    return _ShellScope(
      shell: this,
      child: Scaffold(
        body: SafeArea(
          child: wide
              ? Row(
                  children: [
                    _Sidebar(
                      section: _section,
                      expanded: _sidebarExpanded,
                      onSelect: goTo,
                      onToggle: () => setState(() => _sidebarExpanded = !_sidebarExpanded),
                    ),
                    Expanded(child: pages),
                  ],
                )
              : pages,
        ),
        bottomNavigationBar: wide || keyboardOpen ? null : _bottomBar(),
      ),
    );
  }

  static const _barLeft = [AppSection.dashboard, AppSection.connections];
  static const _barRight = [AppSection.reports, AppSection.settings];

  Widget _bottomBar() {
    NavItem item(AppSection s) => NavItem(s.icon, s.selectedIcon, s.label);
    final sides = [..._barLeft, ..._barRight];
    final index = sides.indexOf(_section);
    return FloatingNavBar(
      left: [for (final s in _barLeft) item(s)],
      right: [for (final s in _barRight) item(s)],
      selected: index < 0 ? null : index,
      centerSelected: _section == AppSection.chat,
      centerLabel: 'Chat',
      onSelected: (i) => goTo(sides[i]),
      onCenter: () => goTo(AppSection.chat),
    );
  }
}

class _Sidebar extends StatelessWidget {
  final AppSection section;
  final bool expanded;
  final ValueChanged<AppSection> onSelect;
  final VoidCallback onToggle;

  const _Sidebar({required this.section, required this.expanded, required this.onSelect, required this.onToggle});

  @override
  Widget build(BuildContext context) {
    final app = AppColors.of(context);
    final user = WorkspaceScope.of(context).user;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      width: expanded ? 232 : 72,
      decoration: BoxDecoration(
        color: app.sidebar,
        border: Border(right: BorderSide(color: app.border)),
      ),
      padding: const EdgeInsets.all(Space.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.xs, vertical: Space.sm),
            child: AppLogo(size: 30, showName: expanded),
          ),
          const SizedBox(height: Space.lg),
          _NewChatButton(expanded: expanded),
          const SizedBox(height: Space.lg),
          for (final s in AppSection.values)
            _NavItem(section: s, selected: s == section, expanded: expanded, onTap: () => onSelect(s)),
          const Spacer(),
          UserMenu(user: user, compact: !expanded),
          const SizedBox(height: Space.sm),
          Align(
            alignment: expanded ? Alignment.centerRight : Alignment.center,
            child: IconButton(
              tooltip: expanded ? 'Collapse sidebar' : 'Expand sidebar',
              icon: Icon(expanded ? Icons.keyboard_double_arrow_left : Icons.keyboard_double_arrow_right, size: 18),
              onPressed: onToggle,
            ),
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final AppSection section;
  final bool selected;
  final bool expanded;
  final VoidCallback onTap;

  const _NavItem({required this.section, required this.selected, required this.expanded, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final color = selected ? Colors.white : colors.onSurfaceVariant;
    final item = Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          gradient: selected ? Brand.gradient : null,
          borderRadius: Radii.medium,
          boxShadow: selected
              ? [BoxShadow(color: Brand.orange.withValues(alpha: 0.3), blurRadius: 14, offset: const Offset(0, 5))]
              : null,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: Radii.medium,
          child: InkWell(
            borderRadius: Radii.medium,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 11),
              child: Row(
                mainAxisAlignment: expanded ? MainAxisAlignment.start : MainAxisAlignment.center,
                children: [
                  Icon(selected ? section.selectedIcon : section.icon, size: 20, color: color),
                  if (expanded) ...[
                    const SizedBox(width: Space.md),
                    Flexible(
                      child: Text(
                        section.label,
                        overflow: TextOverflow.clip,
                        softWrap: false,
                        style: TextStyle(color: color, fontWeight: selected ? FontWeight.w700 : FontWeight.w600),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
    // The visible text (or the tooltip when collapsed) provides the label.
    return Semantics(
      selected: selected,
      button: true,
      child: expanded ? item : Tooltip(message: section.label, child: item),
    );
  }
}


/// "New chat" call-to-action at the top of the sidebar.
class _NewChatButton extends StatelessWidget {
  final bool expanded;

  const _NewChatButton({required this.expanded});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final button = Material(
      color: AppColors.of(context).tint,
      shape: RoundedRectangleBorder(
        borderRadius: Radii.medium,
        side: BorderSide(color: primary.withValues(alpha: 0.3)),
      ),
      child: InkWell(
        borderRadius: Radii.medium,
        onTap: () => AppShell.of(context).openNewChat(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 11),
          child: Row(
            mainAxisAlignment: expanded ? MainAxisAlignment.start : MainAxisAlignment.center,
            children: [
              Icon(Icons.add_comment_rounded, size: 20, color: primary),
              if (expanded) ...[
                const SizedBox(width: Space.md),
                Flexible(
                  child: Text(
                    'New chat',
                    softWrap: false,
                    overflow: TextOverflow.clip,
                    style: TextStyle(color: primary, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    return expanded ? button : Tooltip(message: 'New chat', child: button);
  }
}
