import 'package:flutter/material.dart';

import '../../models/workspace_models.dart';
import '../../services/workspace_services.dart';
import '../../state/workspace.dart';
import '../../theme/app_theme.dart';
import '../../widgets/async_body.dart';
import '../../widgets/feedback.dart';
import '../../widgets/page_layout.dart';
import '../../widgets/settings_tiles.dart';

const _roles = {
  'admin': ('Admin', 'Ask questions, create reports and alerts, edit and delete databases'),
  'analyst': ('Analyst', 'Ask questions and create reports, alerts and pins'),
  'viewer': ('Viewer', 'Ask questions only'),
};

/// Share your databases with teammates (each with a role), and manage teams you belong to.
class TeamScreen extends StatefulWidget {
  const TeamScreen({super.key});

  @override
  State<TeamScreen> createState() => _TeamScreenState();
}

class _TeamScreenState extends State<TeamScreen> {
  final _service = TeamService();
  late Future<TeamOverview> _team = _service.overview();

  void _reload() => setState(() => _team = _service.overview());

  /// Membership changes which databases this user can see.
  void _reloadAll() {
    _reload();
    WorkspaceScope.read(context).refresh();
  }

  Future<void> _invite() async {
    final email = TextEditingController();
    var role = 'viewer';
    final send = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Invite a teammate'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email'),
                ),
                const SizedBox(height: Space.md),
                RadioGroup<String>(
                  groupValue: role,
                  onChanged: (v) => setState(() => role = v ?? 'viewer'),
                  child: Column(
                    children: [
                      for (final entry in _roles.entries)
                        RadioListTile<String>(
                          value: entry.key,
                          contentPadding: EdgeInsets.zero,
                          title: Text(entry.value.$1),
                          subtitle: Text(entry.value.$2),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: Space.sm),
                Text(
                  'They see all your databases with this role. Passwords are never shown to anyone.',
                  style: TextStyle(color: AppColors.of(context).muted, fontSize: 12),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Send invite')),
          ],
        ),
      ),
    );
    if (send != true || !mounted) return;
    if (await runWithToast(context, () => _service.invite(email.text.trim(), role), 'Invitation sent')) _reload();
  }

  Future<void> _changeRole(TeamMember member) async {
    final role = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text('Role for ${member.name.isEmpty ? member.email : member.name}'),
        children: [
          for (final entry in _roles.entries)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, entry.key),
              child: ListTile(
                leading: Icon(entry.key == member.role ? Icons.radio_button_checked : Icons.radio_button_off),
                title: Text(entry.value.$1),
                subtitle: Text(entry.value.$2),
              ),
            ),
        ],
      ),
    );
    if (role == null || role == member.role || !mounted) return;
    if (await runWithToast(context, () => _service.changeRole(member.id, role), 'Role updated')) _reload();
  }

  Future<void> _remove(TeamMember entry, {required bool leaving}) async {
    final confirmed = await confirmDestructive(
      context,
      title: leaving ? 'Leave ${entry.ownerName}\'s team?' : 'Remove ${entry.email}?',
      message: leaving
          ? 'You will lose access to their databases.'
          : 'They lose access to your databases right away.',
    );
    if (!confirmed || !mounted) return;
    if (await runWithToast(context, () => _service.remove(entry.id), leaving ? 'You left the team' : 'Removed')) {
      _reloadAll();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Team')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _invite,
        icon: const Icon(Icons.person_add_alt_1_outlined),
        label: const Text('Invite'),
      ),
      body: AsyncBody<TeamOverview>(
        future: _team,
        onRetry: _reload,
        builder: (context, team) => PageBody(
          maxWidth: 720,
          onRefresh: () async => _reload(),
          children: [
            if (team.invitations.isNotEmpty)
              SettingsGroup(
                title: 'Invitations for you',
                children: [
                  for (final invite in team.invitations)
                    SettingsTile(
                      icon: Icons.mail_outline,
                      title: '${invite.ownerName} invited you',
                      subtitle: 'Role: ${_roles[invite.role]?.$1 ?? invite.role}',
                      trailing: Wrap(
                        spacing: Space.xs,
                        children: [
                          TextButton(
                            onPressed: () async {
                              if (await runWithToast(context, () => _service.decline(invite.id), 'Declined')) _reload();
                            },
                            child: const Text('Decline'),
                          ),
                          FilledButton(
                            onPressed: () async {
                              if (await runWithToast(context, () => _service.accept(invite.id), 'You joined the team')) {
                                _reloadAll();
                              }
                            },
                            child: const Text('Accept'),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            SettingsGroup(
              title: 'People with access to your databases',
              children: [
                if (team.members.isEmpty)
                  const SettingsTile(
                    icon: Icons.group_outlined,
                    title: 'Nobody yet',
                    subtitle: 'Invite teammates to ask questions on your databases.',
                  ),
                for (final member in team.members)
                  SettingsTile(
                    icon: member.pending ? Icons.hourglass_empty_rounded : Icons.person_outline,
                    title: member.name.isEmpty ? member.email : member.name,
                    subtitle:
                        '${_roles[member.role]?.$1 ?? member.role}${member.pending ? ' · Invitation pending' : ' · ${member.email}'}',
                    onTap: () => _changeRole(member),
                    trailing: IconButton(
                      tooltip: 'Remove',
                      icon: const Icon(Icons.person_remove_outlined),
                      onPressed: () => _remove(member, leaving: false),
                    ),
                  ),
              ],
            ),
            if (team.memberships.isNotEmpty)
              SettingsGroup(
                title: 'Teams you belong to',
                children: [
                  for (final membership in team.memberships)
                    SettingsTile(
                      icon: Icons.groups_outlined,
                      title: membership.ownerName,
                      subtitle: '${_roles[membership.role]?.$1 ?? membership.role} · ${membership.ownerEmail}',
                      trailing: TextButton(
                        onPressed: () => _remove(membership, leaving: true),
                        child: const Text('Leave'),
                      ),
                    ),
                ],
              ),
            const SizedBox(height: 80),
          ],
        ),
      ),
    );
  }
}
