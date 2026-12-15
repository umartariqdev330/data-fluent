import 'package:flutter/material.dart';

import '../../services/account_service.dart';
import '../../services/api_client.dart';
import '../../theme/app_theme.dart';
import '../../utils/validators.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/feedback.dart';
import '../../widgets/page_layout.dart';

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_current, _new, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await AccountService().changePassword(currentPassword: _current.text, newPassword: _new.text);
      if (!mounted) return;
      showToast(context, 'Password changed. Other devices were signed out.');
      Navigator.pop(context);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Change password')),
      body: Form(
        key: _formKey,
        child: PageBody(
          maxWidth: 520,
          children: [
            if (_error != null) ...[StatusBanner(_error!), formGap],
            AppTextField(
              controller: _current,
              label: 'Current password',
              password: true,
              autofillHints: const [AutofillHints.password],
              validator: (v) => Validators.required(v, 'Current password'),
            ),
            formGap,
            AppTextField(
              controller: _new,
              label: 'New password',
              password: true,
              helper: 'At least 8 characters, not only numbers.',
              autofillHints: const [AutofillHints.newPassword],
              validator: Validators.password,
            ),
            formGap,
            AppTextField(
              controller: _confirm,
              label: 'Confirm new password',
              password: true,
              validator: (v) => v != _new.text ? 'Passwords do not match' : null,
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: Space.sm),
            Text(
              'For your security, other devices will be signed out.',
              style: TextStyle(fontSize: 12, color: AppColors.of(context).muted),
            ),
            const SizedBox(height: Space.xl),
            AppButton(label: 'Change password', loading: _saving, onPressed: _save, expand: true),
          ],
        ),
      ),
    );
  }
}
