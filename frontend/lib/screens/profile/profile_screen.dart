import 'package:flutter/material.dart';

import '../../state/workspace.dart';
import '../../theme/app_theme.dart';
import '../../widgets/page_layout.dart';
import '../../widgets/settings_tiles.dart';
import '../app_shell.dart';
import 'edit_profile_screen.dart';

/// Read-only profile with personal and business details; the pencil opens the editor.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final user = WorkspaceScope.of(context).user;
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        shape: const Border(),
        actions: [
          IconButton(
            tooltip: 'Edit profile',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => pushPage(context, const EditProfileScreen()),
          ),
          const SizedBox(width: Space.sm),
        ],
      ),
      body: PageBody(
        maxWidth: 640,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(vertical: Space.xxl, horizontal: Space.lg),
            decoration: BoxDecoration(
              color: primary.withValues(alpha: 0.05),
              borderRadius: Radii.large,
              border: Border.all(color: primary.withValues(alpha: 0.18)),
            ),
            child: Column(
              children: [
                UserAvatar(user: user, size: 104, glow: true),
                const SizedBox(height: Space.lg),
                Text(user.displayName, style: theme.textTheme.headlineSmall, textAlign: TextAlign.center),
                const SizedBox(height: Space.xs),
                Text(user.email, style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                if (user.role.isNotEmpty) ...[const SizedBox(height: Space.md), RoleChip(user.role)],
              ],
            ),
          ),
          const SizedBox(height: Space.xl),
          SettingsGroup(
            title: 'Personal details',
            children: [
              DetailRow(icon: Icons.badge_outlined, label: 'Full name', value: user.name),
              DetailRow(icon: Icons.alternate_email, label: 'Email', value: user.email),
              DetailRow(icon: Icons.work_outline, label: 'Role', value: user.role),
            ],
          ),
          SettingsGroup(
            title: 'Business',
            children: [
              DetailRow(icon: Icons.storefront_outlined, label: 'Business', value: user.businessName),
              DetailRow(icon: Icons.category_outlined, label: 'Industry', value: user.industry),
              DetailRow(icon: Icons.groups_outlined, label: 'Staff', value: user.staffSize),
              DetailRow(icon: Icons.place_outlined, label: 'Location', value: user.location),
            ],
          ),
        ],
      ),
    );
  }
}
