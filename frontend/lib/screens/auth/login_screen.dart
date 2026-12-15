import 'package:flutter/material.dart';

import '../../models/user.dart';
import '../../services/api_client.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/validators.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/feedback.dart';
import '../app_shell.dart';
import 'auth_layout.dart';
import 'forgot_password_screen.dart';
import 'signup_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loading || !_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final user = await AuthService().login(
        email: _email.text.trim(),
        password: _password.text,
      );
      if (mounted) openApp(context, user);
    } on TwoFactorRequired catch (required) {
      if (mounted) await _secondStep(required.challenge);
    } on ApiException catch (e) {
      setState(() => _error = e.statusCode == 401
          ? 'That email and password combination is not correct.'
          : e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Asks for the authenticator (or recovery) code and finishes signing in.
  Future<void> _secondStep(String challenge) async {
    final code = TextEditingController();
    String? error;
    var verifying = false;
    final user = await showDialog<User>(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) {
          Future<void> verify() async {
            if (code.text.trim().isEmpty || verifying) return;
            setState(() {
              verifying = true;
              error = null;
            });
            try {
              final user = await AuthService().verifyTwoFactor(challenge, code.text.trim());
              if (context.mounted) Navigator.pop(context, user);
            } on ApiException catch (e) {
              setState(() => error = e.message);
            } finally {
              if (context.mounted) setState(() => verifying = false);
            }
          }

          return AlertDialog(
            title: Row(
              children: [
                Icon(Icons.verified_user_outlined, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: Space.sm),
                const Flexible(child: Text('Two-step sign-in')),
              ],
            ),
            content: SizedBox(
              width: 380,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Enter the 6-digit code from your authenticator app, or one of your recovery codes.'),
                  const SizedBox(height: Space.md),
                  TextField(
                    controller: code,
                    autofocus: true,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 22, letterSpacing: 6, fontWeight: FontWeight.w700),
                    decoration: InputDecoration(hintText: '123456', errorText: error),
                    autofillHints: const [AutofillHints.oneTimeCode],
                    onSubmitted: (_) => verify(),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: verifying ? null : () => Navigator.pop(context), child: const Text('Cancel')),
              AppButton(label: 'Verify', loading: verifying, onPressed: verify),
            ],
          );
        },
      ),
    );
    if (user != null && mounted) openApp(context, user);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;

    return AuthLayout(
      title: 'Welcome back',
      subtitle: 'Sign in to pick up where you left off.',
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null) ...[
              StatusBanner(_error!),
              formGap,
            ],
            AppTextField(
              controller: _email,
              label: 'Email',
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
              hint: 'Enter your password',
              icon: Icons.lock_outline_rounded,
              password: true,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.password],
              validator: (v) => Validators.required(v, 'Password'),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: Space.xs),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ForgotPasswordScreen(
                      initialEmail: _email.text.trim(),
                    ),
                  ),
                ),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  foregroundColor: primary,
                  textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
                child: const Text('Forgot password?'),
              ),
            ),
            const SizedBox(height: Space.md),

            AppButton(
              label: _loading ? 'Signing in…' : 'Sign in',
              icon: Icons.arrow_forward_rounded,
              loading: _loading,
              expand: true,
              onPressed: _submit,
            ),

            const SizedBox(height: Space.xl),

            // Sign Up Row
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  "Don't have an account?",
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: Space.xs),
                TextButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SignupScreen()),
                  ),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: primary,
                    textStyle: const TextStyle(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: const Text('Create account'),
                ),
              ],
            ),

            const SizedBox(height: Space.md),

            // Security Assurance Pill
            Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.lock_rounded,
                    size: 13,
                    color: AppColors.of(context).muted,
                  ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      'Encrypted credentials • Read-only queries',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.of(context).muted,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
