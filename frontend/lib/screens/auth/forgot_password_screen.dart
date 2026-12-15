import 'package:flutter/material.dart';

import '../../services/api_client.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/validators.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/feedback.dart';
import 'auth_layout.dart';

enum _Step { email, reset, done }

/// Reset flow: request a 6-digit code by email, then set a new password with it.
class ForgotPasswordScreen extends StatefulWidget {
  final String initialEmail;

  const ForgotPasswordScreen({super.key, this.initialEmail = ''});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _auth = AuthService();
  final _emailForm = GlobalKey<FormState>();
  final _resetForm = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.initialEmail);
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  _Step _step = _Step.email;
  bool _loading = false;
  String? _error;
  String? _info;

  @override
  void dispose() {
    for (final c in [_email, _code, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await action();
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _sendCode() async {
    if (_loading || !_emailForm.currentState!.validate()) return;
    await _run(() async {
      final message = await _auth.requestPasswordReset(_email.text.trim());
      setState(() {
        _info = message;
        _step = _Step.reset;
      });
    });
  }

  Future<void> _resetPassword() async {
    if (_loading || !_resetForm.currentState!.validate()) return;
    await _run(() async {
      await _auth.confirmPasswordReset(email: _email.text.trim(), code: _code.text.trim(), newPassword: _password.text);
      setState(() => _step = _Step.done);
    });
  }

  @override
  Widget build(BuildContext context) {
    final (title, subtitle) = switch (_step) {
      _Step.email => ('Forgot your password?', "Enter your account email and we'll send you a 6-digit reset code."),
      _Step.reset => ('Check your email', 'Enter the code we sent to ${_email.text.trim()} and choose a new password.'),
      _Step.done => (
        'Password updated',
        'Your password has been reset. For security, you were signed out on all devices.',
      ),
    };
    return AuthLayout(
      title: title,
      subtitle: subtitle,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 200),
        child: KeyedSubtree(key: ValueKey(_step), child: _content()),
      ),
    );
  }

  Widget _content() => switch (_step) {
    _Step.email => _emailStep(),
    _Step.reset => _resetStep(),
    _Step.done => _doneStep(),
  };

  Widget _emailStep() {
    return Form(
      key: _emailForm,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) ...[StatusBanner(_error!), formGap],
          AppTextField(
            controller: _email,
            label: 'Email',
            hint: 'you@company.com',
            icon: Icons.mail_outline,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.email],
            validator: Validators.email,
            onSubmitted: (_) => _sendCode(),
          ),
          const SizedBox(height: Space.xl),
          AppButton(label: 'Send reset code', loading: _loading, onPressed: _sendCode, expand: true),
          const SizedBox(height: Space.md),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Back to log in')),
        ],
      ),
    );
  }

  Widget _resetStep() {
    return Form(
      key: _resetForm,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) StatusBanner(_error!) else if (_info != null) StatusBanner(_info!, tone: BannerTone.info),
          formGap,
          AppTextField(
            controller: _code,
            label: 'Reset code',
            hint: '6-digit code',
            icon: Icons.pin_outlined,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.oneTimeCode],
            validator: (v) => RegExp(r'^\d{6}$').hasMatch(v?.trim() ?? '') ? null : 'Enter the 6-digit code',
          ),
          formGap,
          AppTextField(
            controller: _password,
            label: 'New password',
            icon: Icons.lock_outline,
            password: true,
            helper: 'At least 8 characters, not only numbers.',
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.newPassword],
            validator: Validators.password,
          ),
          formGap,
          AppTextField(
            controller: _confirm,
            label: 'Confirm new password',
            icon: Icons.lock_outline,
            password: true,
            textInputAction: TextInputAction.done,
            validator: (v) => v != _password.text ? 'Passwords do not match' : null,
            onSubmitted: (_) => _resetPassword(),
          ),
          const SizedBox(height: Space.xl),
          AppButton(label: 'Reset password', loading: _loading, onPressed: _resetPassword, expand: true),
          const SizedBox(height: Space.md),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text("Didn't get it?", style: Theme.of(context).textTheme.bodyMedium),
              TextButton(onPressed: _loading ? null : _sendCode, child: const Text('Resend code')),
            ],
          ),
          TextButton(
            onPressed: () => setState(() {
              _step = _Step.email;
              _error = null;
            }),
            child: const Text('Use a different email'),
          ),
        ],
      ),
    );
  }

  Widget _doneStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const StatusBanner.success('You can now log in with your new password.'),
        const SizedBox(height: Space.xl),
        AppButton(label: 'Back to log in', onPressed: () => Navigator.pop(context), expand: true),
      ],
    );
  }
}
