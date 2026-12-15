import 'package:flutter/material.dart';

import '../../services/api_client.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/validators.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/feedback.dart';
import '../app_shell.dart';
import 'auth_layout.dart';

class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    for (final controller in [_name, _email, _password, _confirm]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loading || !_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final user = await AuthService().register(
        name: _name.text.trim(),
        email: _email.text.trim(),
        password: _password.text,
      );
      if (!mounted) return;
      showToast(context, 'Account created. Welcome, ${user.displayName}!');
      openApp(context, user);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;

    return AuthLayout(
      title: 'Create your account',
      subtitle: 'Start querying your databases in natural language in minutes.',
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null) ...[
              StatusBanner(_error!, title: "We couldn't create your account"),
              formGap,
            ],
            AppTextField(
              controller: _name,
              label: 'Full Name',
              hint: 'Alex Morgan',
              icon: Icons.person_outline_rounded,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.name],
              validator: (v) => Validators.required(v, 'Name'),
            ),
            formGap,
            AppTextField(
              controller: _email,
              label: 'Work Email',
              hint: 'you@company.com',
              icon: Icons.alternate_email_rounded,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.email],
              validator: Validators.email,
            ),
            formGap,
            AppTextField(
              controller: _password,
              label: 'Password',
              hint: 'Create a secure password',
              icon: Icons.lock_outline_rounded,
              password: true,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.newPassword],
              validator: Validators.password,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: Space.sm),
            _PasswordRules(password: _password.text),
            formGap,
            AppTextField(
              controller: _confirm,
              label: 'Confirm Password',
              hint: 'Repeat your password',
              icon: Icons.lock_reset_rounded,
              password: true,
              textInputAction: TextInputAction.done,
              validator: (v) =>
                  v != _password.text ? 'Passwords do not match' : null,
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: Space.xl),

            AppButton(
              label: _loading ? 'Creating account…' : 'Create my account',
              icon: Icons.arrow_forward_rounded,
              loading: _loading,
              expand: true,
              onPressed: _submit,
            ),

            const SizedBox(height: Space.lg),

            // Already have account link
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Already have an account?',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: Space.xs),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: primary,
                    textStyle: const TextStyle(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: const Text('Log in'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Live checklist of the backend's password rules with modern pill styling.
class _PasswordRules extends StatelessWidget {
  final String password;

  const _PasswordRules({required this.password});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: Space.sm,
      runSpacing: Space.xs,
      children: [
        _Rule('8+ characters', password.length >= 8),
        _Rule(
          'Letters & numbers',
          password.isNotEmpty && !RegExp(r'^\d+$').hasMatch(password),
        ),
        const _Rule('Avoid common words', null),
      ],
    );
  }
}

class _Rule extends StatelessWidget {
  final String label;
  final bool? met; // null = checked by the server

  const _Rule(this.label, this.met);

  @override
  Widget build(BuildContext context) {
    final app = AppColors.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final (color, icon, bg) = switch (met) {
      true => (
          app.success,
          Icons.check_circle_rounded,
          app.success.withValues(alpha: isDark ? 0.16 : 0.08),
        ),
      false => (
          app.muted,
          Icons.radio_button_unchecked_rounded,
          isDark
              ? Colors.white.withValues(alpha: 0.04)
              : AppColors.of(context).tint,
        ),
      null => (
          app.muted,
          Icons.info_outline_rounded,
          isDark
              ? Colors.white.withValues(alpha: 0.04)
              : AppColors.of(context).tint,
        ),
    };

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: met == true ? app.success.withValues(alpha: 0.3) : app.border,
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: met == true ? FontWeight.w600 : FontWeight.w500,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
