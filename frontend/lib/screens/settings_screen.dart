import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/account_service.dart';
import '../services/api_client.dart';
import '../state/preferences.dart';
import '../state/workspace.dart';
import '../theme/app_theme.dart';
import '../widgets/app_logo.dart';
import '../widgets/feedback.dart';
import '../widgets/page_layout.dart';
import '../widgets/settings_tiles.dart';
import 'app_shell.dart';
import 'auth/login_screen.dart';
import 'features/admin_screen.dart';
import 'features/shared_links_screen.dart';
import 'features/team_screen.dart';
import 'features/two_factor_screen.dart';
import 'features/usage_screen.dart';
import 'profile/profile_screen.dart';
import 'settings/change_password_screen.dart';
import 'settings/help_screen.dart';
import 'settings/sessions_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _account = AccountService();
  late Future<AppConfig> _config = _account.config();

  void _open(Widget page) => pushPage(context, page);

  @override
  Widget build(BuildContext context) {
    final prefs = Preferences.instance;

    return ListenableBuilder(
      listenable: Listenable.merge([prefs.aiInsights, prefs.themeMode, prefs.language, prefs.showQuery]),
      builder: (context, _) => FutureBuilder<AppConfig>(
        future: _config,
        builder: (context, snapshot) {
          final config = snapshot.data;
          final user = WorkspaceScope.of(context).user;
          return PageBody(
            maxWidth: 720,
            onRefresh: () async => setState(() => _config = _account.config()),
            children: [
              const PageHeader(
                title: 'Settings',
                subtitle: 'Manage your profile and app preferences',
              ),
              _ProfileCard(onTap: () => _open(const ProfileScreen())),
              const SizedBox(height: Space.xl),
              SettingsGroup(
                title: 'AI',
                children: [
                  SettingsSwitchTile(
                    icon: Icons.insights_outlined,
                    iconColor: Brand.tiles[1],
                    title: 'AI insights',
                    subtitle: 'Summaries, findings and actions from result statistics only, never raw rows',
                    value: prefs.aiInsights.value,
                    onChanged: prefs.setAiInsights,
                  ),
                ],
              ),
              SettingsGroup(
                title: 'Workspace',
                children: [
                  SettingsTile(
                    icon: Icons.group_outlined,
                    iconColor: Brand.tiles[0],
                    title: 'Team',
                    subtitle: 'Share your databases with teammates and roles',
                    onTap: () => _open(const TeamScreen()),
                  ),
                  SettingsTile(
                    icon: Icons.data_usage_rounded,
                    iconColor: Brand.tiles[3],
                    title: 'Usage',
                    subtitle: 'Your questions, AI tokens and estimated cost',
                    onTap: () => _open(const UsageScreen()),
                  ),
                  if (user.isStaff)
                    SettingsTile(
                      icon: Icons.admin_panel_settings_outlined,
                      iconColor: Brand.tiles[6],
                      title: 'Admin panel',
                      subtitle: 'Users, activity and AI cost across $appName',
                      onTap: () => _open(const AdminScreen()),
                    ),
                ],
              ),
              SettingsGroup(
                title: 'Security & privacy',
                children: [
                  SettingsTile(
                    icon: Icons.lock_outline_rounded,
                    iconColor: const Color(0xFFF59E0B),
                    title: 'Change password',
                    subtitle: 'Update your login password regularly',
                    onTap: () => _open(const ChangePasswordScreen()),
                  ),
                  SettingsTile(
                    icon: Icons.devices_outlined,
                    iconColor: const Color(0xFF10B981),
                    title: 'Active sessions',
                    subtitle: 'Devices signed in to your account',
                    onTap: () => _open(const SessionsScreen()),
                  ),
                  SettingsTile(
                    icon: Icons.verified_user_outlined,
                    iconColor: Brand.tiles[3],
                    title: 'Two-step sign-in',
                    subtitle: user.twoFactorEnabled ? 'On · authenticator app' : 'Off · add a code from your phone',
                    onTap: () => _open(const TwoFactorScreen()),
                  ),
                  SettingsTile(
                    icon: Icons.link_rounded,
                    iconColor: Brand.tiles[4],
                    title: 'Shared links',
                    subtitle: 'Report links you shared, and revoke them',
                    onTap: () => _open(const SharedLinksScreen()),
                  ),
                ],
              ),
              SettingsGroup(
                title: 'Application',
                children: [
                  SettingsSwitchTile(
                    icon: prefs.themeMode.value == ThemeMode.dark
                        ? Icons.dark_mode_outlined
                        : Icons.light_mode_outlined,
                    iconColor: Brand.tiles[6],
                    title: 'Dark mode',
                    subtitle: prefs.themeMode.value == ThemeMode.dark ? 'Enabled' : 'Disabled',
                    value: prefs.themeMode.value == ThemeMode.dark,
                    onChanged: (on) => prefs.setThemeMode(on ? ThemeMode.dark : ThemeMode.light),
                  ),
                  SettingsTile(
                    icon: Icons.translate_rounded,
                    iconColor: Brand.tiles[1],
                    title: 'Answer language',
                    subtitle: prefs.language.value.label,
                    onTap: _chooseLanguage,
                  ),
                  SettingsSwitchTile(
                    icon: Icons.code_rounded,
                    iconColor: Brand.tiles[4],
                    title: 'Show generated query',
                    subtitle: 'Show the SQL / MongoDB query under each answer',
                    value: prefs.showQuery.value,
                    onChanged: prefs.setShowQuery,
                  ),
                  SettingsTile(
                    icon: Icons.info_outline_rounded,
                    iconColor: Brand.tiles[0],
                    title: 'About $appName',
                    subtitle: config == null ? null : 'Version ${config.version}',
                    onTap: () => _showAbout(config),
                  ),
                ],
              ),
              SettingsGroup(
                title: 'Support & feedback',
                children: [
                  SettingsTile(
                    icon: Icons.help_outline_rounded,
                    iconColor: Brand.tiles[3],
                    title: 'Help center',
                    subtitle: 'Documentation, guides, and query tutorials',
                    onTap: () => _open(const HelpScreen()),
                  ),
                  if (config != null && config.supportEmail.isNotEmpty)
                    SettingsTile(
                      icon: Icons.mail_outline_rounded,
                      iconColor: Brand.tiles[2],
                      title: 'Contact support',
                      subtitle: config.supportEmail,
                      onTap: () => _contactSupport(config.supportEmail),
                    ),
                  SettingsTile(
                    icon: Icons.rate_review_outlined,
                    iconColor: Brand.tiles[5],
                    title: 'Send feedback',
                    subtitle: 'Share your ideas or report an issue',
                    onTap: _sendFeedback,
                  ),
                ],
              ),
              SettingsGroup(
                title: 'Danger zone',
                destructive: true,
                children: [
                  SettingsTile(
                    icon: Icons.logout_rounded,
                    title: 'Log out',
                    subtitle: 'Sign out of your account on this device',
                    destructive: true,
                    onTap: () => logOut(context),
                  ),
                  SettingsTile(
                    icon: Icons.delete_forever_outlined,
                    title: 'Delete account',
                    subtitle: 'Permanently removes your workspace and data',
                    destructive: true,
                    onTap: _deleteAccount,
                  ),
                ],
              ),
              _Footer(version: config?.version),
            ],
          );
        },
      ),
    );
  }

  void _showAbout(AppConfig? config) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final app = AppColors.of(context);

    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        contentPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const AppLogo(size: 28, showName: false),
            ),
            const SizedBox(width: Space.md),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(appName, style: TextStyle(fontWeight: FontWeight.w800)),
                if (config != null)
                  Text(
                    'Version ${config.version}',
                    style: TextStyle(fontSize: 12, color: app.muted, fontWeight: FontWeight.w500),
                  ),
              ],
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.of(context).tint,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: app.border),
              ),
              child: Row(
                children: [
                  Icon(Icons.shield_outlined, color: theme.colorScheme.primary, size: 20),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Safe & Read-Only Architecture',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: Space.md),
            Text(
              'Ask your databases questions in plain English. Queries are verified and read-only. Your raw table records are never sent to external AI providers.',
              style: TextStyle(color: isDark ? Colors.white70 : Colors.black87, height: 1.45, fontSize: 13),
            ),
          ],
        ),
        actions: [
          FilledButton.tonal(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _chooseLanguage() async {
    final prefs = Preferences.instance;
    final choice = await showDialog<AnswerLanguage>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Answer language'),
        children: [
          for (final language in AnswerLanguage.values)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, language),
              child: Row(
                children: [
                  Icon(
                    language == prefs.language.value ? Icons.radio_button_checked : Icons.radio_button_off,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: Space.md),
                  Text(language.label),
                ],
              ),
            ),
          const Padding(
            padding: EdgeInsets.fromLTRB(24, 8, 24, 8),
            child: Text(
              'Summaries and explanations use this language. You can ask in any language.',
              style: TextStyle(fontSize: 12),
            ),
          ),
        ],
      ),
    );
    if (choice != null) prefs.setLanguage(choice);
  }

  void _contactSupport(String email) {
    Clipboard.setData(ClipboardData(text: email));
    showToast(context, 'Support email copied: $email');
  }

  Future<void> _sendFeedback() async {
    final message = await _promptText(
      title: 'Send feedback',
      hint: 'What do you like, or what could be better?',
      action: 'Send',
    );
    if (message == null || message.isEmpty || !mounted) return;
    try {
      await _account.sendFeedback(message);
      if (mounted) showToast(context, 'Thanks! Your feedback was sent.');
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message, error: true);
    }
  }

  Future<void> _deleteAccount() async {
    final password = await _promptText(
      title: 'Delete your account?',
      message: 'This permanently deletes your account, saved connections and chat history. It cannot be undone.',
      hint: 'Enter your password to confirm',
      action: 'Delete account',
      obscure: true,
      destructive: true,
    );
    if (password == null || password.isEmpty || !mounted) return;
    try {
      await _account.deleteAccount(password);
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message, error: true);
    }
  }

  /// A dialog with one text field. Returns the text, or null when cancelled.
  Future<String?> _promptText({
    required String title,
    required String hint,
    required String action,
    String? message,
    bool obscure = false,
    bool destructive = false,
  }) async {
    final controller = TextEditingController();
    final theme = Theme.of(context);
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
        contentPadding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        title: Row(
          children: [
            if (destructive)
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: Icon(Icons.warning_amber_rounded, color: theme.colorScheme.error, size: 24),
              ),
            Flexible(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w800))),
          ],
        ),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (message != null) ...[
                Text(
                  message,
                  style: TextStyle(
                    color: destructive ? theme.colorScheme.error : null,
                    fontSize: 13.5,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: Space.lg),
              ],
              TextField(
                controller: controller,
                autofocus: true,
                obscureText: obscure,
                minLines: obscure ? 1 : 4,
                maxLines: obscure ? 1 : 8,
                maxLength: obscure ? null : 4000,
                decoration: InputDecoration(
                  hintText: hint,
                  filled: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: destructive ? FilledButton.styleFrom(backgroundColor: theme.colorScheme.error) : null,
            onPressed: () => Navigator.pop(context, obscure ? controller.text : controller.text.trim()),
            child: Text(action),
          ),
        ],
      ),
    );
    controller.dispose();
    return result;
  }
}

class _ProfileCard extends StatelessWidget {
  final VoidCallback onTap;

  const _ProfileCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final user = WorkspaceScope.of(context).user;
    final theme = Theme.of(context);

    return Container(
      decoration: BoxDecoration(
        gradient: Brand.gradient,
        borderRadius: Radii.xlarge,
        boxShadow: [BoxShadow(color: Brand.orange.withValues(alpha: 0.3), blurRadius: 26, offset: const Offset(0, 10))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          splashColor: Colors.white.withValues(alpha: 0.12),
          child: Stack(
            children: [
              Positioned(
                top: -40,
                right: -30,
                child: Container(
                  width: 140,
                  height: 140,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.1)),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(Space.xl),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
                      child: UserAvatar(user: user, size: 64),
                    ),
                    const SizedBox(width: Space.lg),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  user.displayName,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 19,
                                    color: Colors.white,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              // Shown only when it means something: two-step sign-in is on.
                              if (user.twoFactorEnabled) ...[
                                const SizedBox(width: 6),
                                const Tooltip(
                                  message: 'Two-step sign-in is on',
                                  child: Icon(Icons.verified_user_rounded, size: 17, color: Colors.white),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            user.email,
                            style: TextStyle(color: Colors.white.withValues(alpha: 0.88), fontSize: 13),
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (user.role.isNotEmpty) ...[
                            const SizedBox(height: Space.sm),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.22),
                                borderRadius: Radii.pill,
                              ),
                              child: Text(
                                user.role,
                                style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: Space.md),
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.22), shape: BoxShape.circle),
                      child: const Icon(Icons.edit_rounded, size: 18, color: Colors.white),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  final String? version;

  const _Footer({this.version});

  @override
  Widget build(BuildContext context) {
    final app = AppColors.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.only(top: Space.md, bottom: Space.xxl),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: theme.colorScheme.primary.withValues(alpha: isDark ? 0.12 : 0.08),
              border: Border.all(
                color: theme.colorScheme.primary.withValues(alpha: 0.2),
              ),
            ),
            child: const AppLogo(size: 32, showName: false),
          ),
          const SizedBox(height: Space.md),
          Text(
            appName,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Ask your databases in natural language',
            style: TextStyle(color: app.muted, fontSize: 13),
          ),
          if (version != null) ...[
            const SizedBox(height: Space.sm),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.of(context).tint,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: app.border),
              ),
              child: Text(
                'v$version',
                style: TextStyle(
                  color: app.muted,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
