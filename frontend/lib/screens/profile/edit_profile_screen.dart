import 'package:flutter/material.dart';

import '../../models/user.dart';
import '../../services/account_service.dart';
import '../../services/api_client.dart';
import '../../state/workspace.dart';
import '../../theme/app_theme.dart';
import '../../utils/validators.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/feedback.dart';
import '../../widgets/page_layout.dart';

/// Edit name, role and business details. Email is fixed (it's the login).
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  static const staffSizes = ['', '1-10', '11-50', '51-200', '201-500', '500+'];

  final _formKey = GlobalKey<FormState>();
  late final User _user = WorkspaceScope.read(context).user;
  late final _name = TextEditingController(text: _user.name);
  late final _role = TextEditingController(text: _user.role);
  late final _business = TextEditingController(text: _user.businessName);
  late final _industry = TextEditingController(text: _user.industry);
  late final _location = TextEditingController(text: _user.location);
  late String _staff = staffSizes.contains(_user.staffSize) ? _user.staffSize : '';
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _role, _business, _industry, _location]) {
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
      final updated = await AccountService().updateProfile(
        ProfileInput(
          name: _name.text.trim(),
          role: _role.text.trim(),
          businessName: _business.text.trim(),
          industry: _industry.text.trim(),
          staffSize: _staff,
          location: _location.text.trim(),
        ),
      );
      if (!mounted) return;
      WorkspaceScope.read(context).updateUser(updated);
      showToast(context, 'Profile updated');
      Navigator.pop(context);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Edit profile')),
      body: Form(
        key: _formKey,
        child: PageBody(
          maxWidth: 560,
          children: [
            if (_error != null) ...[StatusBanner(_error!), formGap],
            Text('Personal details', style: theme.textTheme.titleSmall),
            const SizedBox(height: Space.md),
            AppTextField(
              controller: _name,
              label: 'Full name',
              validator: (v) => Validators.required(v, 'Name'),
              autofillHints: const [AutofillHints.name],
            ),
            formGap,
            AppTextField(controller: _role, label: 'Role', hint: 'e.g. Shop Owner, Manager'),
            formGap,
            Text(
              'Email: ${_user.email} (used to log in, can\'t be changed here)',
              style: theme.textTheme.bodySmall?.copyWith(color: AppColors.of(context).muted),
            ),
            const SizedBox(height: Space.xl),
            Text('Business', style: theme.textTheme.titleSmall),
            const SizedBox(height: Space.md),
            AppTextField(controller: _business, label: 'Business name', hint: 'e.g. Al-Shifa Medical Store'),
            formGap,
            AppTextField(controller: _industry, label: 'Industry', hint: 'e.g. Pharmacy & Medical'),
            formGap,
            Text('Staff', style: theme.textTheme.labelLarge),
            const SizedBox(height: 6),
            DropdownButtonFormField<String>(
              initialValue: _staff,
              items: [
                for (final size in staffSizes)
                  DropdownMenuItem(value: size, child: Text(size.isEmpty ? 'Not set' : '$size people')),
              ],
              onChanged: (value) => setState(() => _staff = value ?? ''),
            ),
            formGap,
            AppTextField(controller: _location, label: 'Location', hint: 'e.g. Gulberg, Lahore'),
            const SizedBox(height: Space.xl),
            AppButton(label: 'Save changes', icon: Icons.check, loading: _saving, onPressed: _save, expand: true),
          ],
        ),
      ),
    );
  }
}
