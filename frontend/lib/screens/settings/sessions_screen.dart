import 'package:flutter/material.dart';

import '../../services/account_service.dart';
import '../../services/api_client.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/app_button.dart';
import '../../widgets/feedback.dart';
import '../../widgets/page_layout.dart';
import '../../widgets/settings_tiles.dart';
import '../../widgets/skeleton.dart';

/// Devices signed in to the account, with sign-out per device.
class SessionsScreen extends StatefulWidget {
  const SessionsScreen({super.key});

  @override
  State<SessionsScreen> createState() => _SessionsScreenState();
}

class _SessionsScreenState extends State<SessionsScreen> {
  final _account = AccountService();
  late Future<List<Session>> _sessions = _account.sessions();

  void _reload() => setState(() => _sessions = _account.sessions());

  Future<void> _run(Future<void> Function() action, String done) async {
    try {
      await action();
      if (mounted) showToast(context, done);
      _reload();
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Active sessions')),
      body: FutureBuilder<List<Session>>(
        future: _sessions,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const PageBody(
              maxWidth: 640,
              children: [
                SkeletonCard(),
                SizedBox(height: Space.md),
                SkeletonCard(),
              ],
            );
          }
          if (snapshot.hasError) {
            final error = snapshot.error;
            return ErrorState(
              message: error is ApiException ? error.message : 'Could not load sessions.',
              onRetry: _reload,
            );
          }
          final sessions = snapshot.data!;
          final others = sessions.where((s) => !s.current).length;
          return PageBody(
            maxWidth: 640,
            children: [
              SettingsGroup(
                title: '${plural(sessions.length, 'device')} signed in',
                children: [
                  for (final session in sessions)
                    SettingsTile(
                      icon: session.device.contains('Android') || session.device.contains('iPhone')
                          ? Icons.smartphone_outlined
                          : Icons.computer_outlined,
                      title: session.device,
                      subtitle: session.current ? 'This device' : 'Signed in ${timeAgo(session.createdAt)}',
                      trailing: session.current
                          ? Icon(Icons.check_circle, color: AppColors.of(context).success, size: 20)
                          : TextButton(
                              onPressed: () => _run(() => _account.revokeSession(session.id), 'Device signed out'),
                              child: const Text('Sign out'),
                            ),
                    ),
                ],
              ),
              if (others > 0)
                AppButton.secondary(
                  label: 'Sign out all other devices',
                  icon: Icons.logout,
                  onPressed: () => _run(_account.revokeOtherSessions, 'Other devices signed out'),
                ),
            ],
          );
        },
      ),
    );
  }
}
