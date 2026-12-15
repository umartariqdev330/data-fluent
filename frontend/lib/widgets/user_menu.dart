import 'package:flutter/material.dart';

import '../models/user.dart';
import '../screens/app_shell.dart';
import '../theme/app_theme.dart';

/// Avatar button with the profile menu (settings, log out).
class UserMenu extends StatelessWidget {
  final User user;
  final bool compact;

  const UserMenu({super.key, required this.user, this.compact = true});

  String get _initials {
    final parts = user.displayName.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    return parts.take(2).map((p) => p[0].toUpperCase()).join();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final avatar = Container(
      width: 34,
      height: 34,
      alignment: Alignment.center,
      decoration: const BoxDecoration(shape: BoxShape.circle, gradient: Brand.gradient),
      child: Text(
        _initials,
        style: const TextStyle(fontSize: 12.5, color: Colors.white, fontWeight: FontWeight.w800),
      ),
    );

    return PopupMenuButton<String>(
      tooltip: 'Account',
      position: PopupMenuPosition.under,
      onSelected: (value) => value == 'logout' ? logOut(context) : AppShell.of(context).goTo(AppSection.settings),
      itemBuilder: (_) => [
        PopupMenuItem(
          enabled: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(user.displayName, style: theme.textTheme.titleSmall),
              Text(user.email, style: theme.textTheme.bodySmall),
            ],
          ),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem(value: 'settings', child: Text('Settings')),
        const PopupMenuItem(value: 'logout', child: Text('Log out')),
      ],
      child: compact
          ? Padding(padding: const EdgeInsets.all(Space.xs), child: avatar)
          : Padding(
              padding: const EdgeInsets.all(Space.xs),
              child: Row(
                children: [
                  avatar,
                  const SizedBox(width: Space.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(user.displayName, style: theme.textTheme.labelLarge, overflow: TextOverflow.ellipsis),
                        Text(
                          user.email,
                          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.unfold_more, size: 16, color: theme.colorScheme.onSurfaceVariant),
                ],
              ),
            ),
    );
  }
}
