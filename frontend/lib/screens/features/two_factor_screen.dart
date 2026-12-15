import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../services/auth_service.dart';
import '../../state/workspace.dart';
import '../../theme/app_theme.dart';
import '../../widgets/async_body.dart';
import '../../widgets/page_layout.dart';

/// Turn two-step sign-in (authenticator app) on or off, and get new recovery codes.
class TwoFactorScreen extends StatefulWidget {
  const TwoFactorScreen({super.key});

  @override
  State<TwoFactorScreen> createState() => _TwoFactorScreenState();
}

class _TwoFactorScreenState extends State<TwoFactorScreen> {
  final _auth = AuthService();
  final _code = TextEditingController();
  TwoFactorSetup? _setup;
  List<String>? _recoveryCodes;
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() => _busy = true);
    await runWithToast(context, () async => _setup = await _auth.startTwoFactorSetup(), '');
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _enable() async {
    setState(() => _busy = true);
    await runWithToast(context, () async {
      final (codes, user) = await _auth.enableTwoFactor(_code.text.trim());
      if (!mounted) return;
      WorkspaceScope.read(context).updateUser(user);
      setState(() {
        _recoveryCodes = codes;
        _setup = null;
        _code.clear();
      });
    }, 'Two-step sign-in is on');
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _disable() async {
    final password = TextEditingController();
    final code = TextEditingController();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Turn off two-step sign-in?'),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: password, obscureText: true, decoration: const InputDecoration(labelText: 'Password')),
              const SizedBox(height: Space.md),
              TextField(controller: code, decoration: const InputDecoration(labelText: 'Code from your app')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Turn off')),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    await runWithToast(context, () async {
      final user = await _auth.disableTwoFactor(password: password.text, code: code.text.trim());
      if (mounted) WorkspaceScope.read(context).updateUser(user);
    }, 'Two-step sign-in is off');
  }

  Future<void> _newCodes() async {
    final code = TextEditingController();
    final go = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('New recovery codes'),
        content: TextField(controller: code, decoration: const InputDecoration(labelText: 'Code from your app')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Create')),
        ],
      ),
    );
    if (go != true || !mounted) return;
    await runWithToast(context, () async {
      final codes = await _auth.newRecoveryCodes(code.text.trim());
      if (mounted) setState(() => _recoveryCodes = codes);
    }, 'New recovery codes created; the old ones no longer work');
  }

  @override
  Widget build(BuildContext context) {
    final enabled = WorkspaceScope.of(context).user.twoFactorEnabled;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Two-step sign-in')),
      body: PageBody(
        maxWidth: 560,
        children: [
          Row(
            children: [
              Icon(enabled ? Icons.verified_user : Icons.shield_outlined,
                  color: enabled ? AppColors.of(context).success : theme.colorScheme.primary, size: 32),
              const SizedBox(width: Space.md),
              Expanded(
                child: Text(
                  enabled
                      ? 'On. Signing in needs your password and a code from your authenticator app.'
                      : 'Add a second step to sign-in: a 6-digit code from an authenticator app '
                          '(Google Authenticator, Microsoft Authenticator, Authyâ€¦).',
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.xl),
          if (_recoveryCodes != null) _RecoveryCodes(codes: _recoveryCodes!),
          if (!enabled && _setup == null)
            FilledButton.icon(
              onPressed: _busy ? null : _start,
              icon: const Icon(Icons.qr_code_2),
              label: const Text('Set up'),
            ),
          if (!enabled && _setup != null) ...[
            Text('1. Scan this QR code with your authenticator app', style: theme.textTheme.titleSmall),
            const SizedBox(height: Space.md),
            Center(
              child: Container(
                color: Colors.white,
                padding: const EdgeInsets.all(Space.md),
                child: QrImageView(data: _setup!.otpauthUrl, size: 200),
              ),
            ),
            const SizedBox(height: Space.sm),
            Center(
              child: SelectableText('Or enter this key: ${_setup!.secret}', style: monoFont.copyWith(fontSize: 12)),
            ),
            const SizedBox(height: Space.lg),
            Text('2. Enter the 6-digit code it shows', style: theme.textTheme.titleSmall),
            const SizedBox(height: Space.sm),
            TextField(
              controller: _code,
              keyboardType: TextInputType.number,
              maxLength: 6,
              decoration: const InputDecoration(hintText: '123456'),
              onSubmitted: (_) => _enable(),
            ),
            FilledButton(onPressed: _busy ? null : _enable, child: const Text('Turn on')),
          ],
          if (enabled) ...[
            OutlinedButton.icon(
              onPressed: _newCodes,
              icon: const Icon(Icons.key_outlined),
              label: const Text('Create new recovery codes'),
            ),
            const SizedBox(height: Space.md),
            TextButton.icon(
              onPressed: _disable,
              icon: Icon(Icons.remove_moderator_outlined, color: theme.colorScheme.error),
              label: Text('Turn off two-step sign-in', style: TextStyle(color: theme.colorScheme.error)),
            ),
          ],
        ],
      ),
    );
  }
}

class _RecoveryCodes extends StatelessWidget {
  final List<String> codes;

  const _RecoveryCodes({required this.codes});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: Space.xl),
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: AppColors.of(context).codeBackground,
        borderRadius: Radii.medium,
        border: Border.all(color: AppColors.of(context).border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Save your recovery codes', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: Space.xs),
          const Text('Each code works once if you lose your phone. They are shown only now.'),
          const SizedBox(height: Space.md),
          Wrap(
            spacing: Space.lg,
            runSpacing: Space.sm,
            children: [for (final code in codes) Text(code, style: monoFont.copyWith(fontSize: 15))],
          ),
          const SizedBox(height: Space.md),
          TextButton.icon(
            onPressed: () => Clipboard.setData(ClipboardData(text: codes.join('\n'))),
            icon: const Icon(Icons.copy, size: 16),
            label: const Text('Copy codes'),
          ),
        ],
      ),
    );
  }
}
