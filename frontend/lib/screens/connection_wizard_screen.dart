import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../models/db_connection.dart';
import '../services/api_client.dart';
import '../services/connection_service.dart';
import '../services/workspace_services.dart';
import '../state/workspace.dart';
import '../theme/app_theme.dart';
import '../theme/db_visuals.dart';
import '../utils/validators.dart';
import '../widgets/app_button.dart';
import '../widgets/app_text_field.dart';
import '../widgets/db_widgets.dart';
import '../widgets/feedback.dart';
import 'app_shell.dart';
import 'connection_detail_screen.dart';
import 'table_selection_screen.dart';

/// Three-step flow to add a connection (or edit [existing]): choose engine, details, test & save.
class ConnectionWizardScreen extends StatefulWidget {
  final DbConnection? existing;

  const ConnectionWizardScreen({super.key, this.existing});

  @override
  State<ConnectionWizardScreen> createState() => _ConnectionWizardScreenState();
}

class _ConnectionWizardScreenState extends State<ConnectionWizardScreen> {
  static const _steps = ['Database', 'Connect'];

  final _service = ConnectionService();
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.existing?.name);
  late final _host = TextEditingController(text: widget.existing?.host ?? 'localhost');
  late final _port = TextEditingController(text: '${widget.existing?.port ?? ''}');
  late final _database = TextEditingController(text: widget.existing?.databaseName);
  late final _username = TextEditingController(text: widget.existing?.username);
  final _password = TextEditingController();
  late final _authSource = TextEditingController(text: widget.existing?.authSource);

  late final _sshHost = TextEditingController(text: widget.existing?.sshHost);
  late final _sshPort = TextEditingController(text: '${widget.existing?.sshPort ?? 22}');
  late final _sshUser = TextEditingController(text: widget.existing?.sshUsername);
  final _sshPassword = TextEditingController();
  final _sshKey = TextEditingController();

  late int _step = _isEdit ? 1 : 0;
  late DbType? _type = widget.existing?.dbType;
  late bool _useSsl = widget.existing?.useSsl ?? false;
  late bool _useSrv = widget.existing?.useSrv ?? false;
  late bool _useSsh = widget.existing?.sshEnabled ?? false;
  bool _uploading = false;
  bool _testing = false;
  bool _saving = false;
  ConnectionTestResult? _testResult;
  String? _error;

  bool get _isEdit => widget.existing != null;
  bool get _isMongo => _type == DbType.mongodb;

  /// Stored passwords and keys never leave the server, so testing edits needs them re-entered.
  bool get _canTest {
    if (!_isEdit) return true;
    final existing = widget.existing!;
    final dbSecretOk = !existing.hasPassword || _password.text.isNotEmpty;
    final sshSecretOk = !_useSsh ||
        !(existing.hasSshPassword || existing.hasSshKey) ||
        _sshPassword.text.isNotEmpty ||
        _sshKey.text.isNotEmpty;
    return dbSecretOk && sshSecretOk;
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _host,
      _port,
      _database,
      _username,
      _password,
      _authSource,
      _sshHost,
      _sshPort,
      _sshUser,
      _sshPassword,
      _sshKey,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  ConnectionInput get _input => ConnectionInput(
    name: _name.text.trim(),
    dbType: _type!,
    host: _host.text.trim(),
    port: int.tryParse(_port.text) ?? _type?.defaultPort ?? 5432,
    databaseName: _database.text.trim(),
    username: _username.text.trim(),
    password: _password.text,
    useSsl: _useSsl,
    useSrv: _isMongo && _useSrv,
    authSource: _isMongo ? _authSource.text.trim() : '',
    limits: widget.existing?.limits ?? const SchemaLimits(
      maxSchemaTables: 1000,
      maxPromptTables: 40,
      sampleSize: 50,
    ),
    sshEnabled: _useSsh,
    sshHost: _useSsh ? _sshHost.text.trim() : '',
    sshPort: int.tryParse(_sshPort.text) ?? 22,
    sshUsername: _useSsh ? _sshUser.text.trim() : '',
    sshPassword: _useSsh ? _sshPassword.text : '',
    sshPrivateKey: _useSsh ? _sshKey.text.trim() : '',
  );

  /// Adds an uploaded CSV/Excel file as a data source instead of a database server.
  Future<void> _uploadFile() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['csv', 'tsv', 'txt', 'xlsx', 'xlsm'],
    );
    if (file == null || !mounted) return;
    setState(() {
      _uploading = true;
      _error = null;
    });
    try {
      final (connection, tables) = await FileUploadService().upload(file.name, await file.readAsBytes());
      if (!mounted) return;
      WorkspaceScope.read(context).upsertConnection(connection);
      final rows = tables.fold<int>(0, (sum, t) => sum + (t['rows'] as num).toInt());
      showToast(context, '${connection.name} added: ${tables.length} table(s), $rows rows');
      replacePage(context, ConnectionDetailScreen(connectionId: connection.id));
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  void _selectType(DbType type) {
    setState(() {
      final isDefault = _port.text.isEmpty || DbType.values.any((t) => '${t.defaultPort}' == _port.text);
      if (isDefault) _port.text = '${type.defaultPort}';
      if (_name.text.isEmpty || DbType.values.any((t) => _name.text == 'My ${t.label} database')) {
        _name.text = 'My ${type.label} database';
      }
      _type = type;
      _testResult = null;
    });
  }

  void _next() {
    if (_step == 0 && _type == null) return;
    setState(() {
      _step++;
      _error = null;
    });
  }

  void _back() => setState(() {
    _step--;
    _error = null;
  });

  Future<void> _test() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _testing = true;
      _testResult = null;
      _error = null;
    });
    try {
      final result = await _service.testUnsaved(_input);
      setState(() => _testResult = result);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _connectAndSave() async {
    if (!_formKey.currentState!.validate()) return;

    if (_canTest && _testResult?.ok != true) {
      setState(() {
        _testing = true;
        _testResult = null;
        _error = null;
      });

      try {
        final result = await _service.testUnsaved(_input);
        if (!mounted) return;
        setState(() {
          _testResult = result;
          _testing = false;
        });

        if (!result.ok) {
          return;
        }
      } on ApiException catch (e) {
        if (!mounted) return;
        setState(() {
          _error = e.message;
          _testing = false;
        });
        return;
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _error = e.toString();
          _testing = false;
        });
        return;
      }
    }

    _save();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final saved = _isEdit ? await _service.update(widget.existing!.id, _input) : await _service.create(_input);
      if (!mounted) return;
      WorkspaceScope.read(context).upsertConnection(saved);
      showToast(context, _isEdit ? 'Connection updated' : '${saved.name} connected & added');
      if (_isEdit) {
        Navigator.pop(context, saved);
      } else {
        replacePage(context, TableSelectionScreen(connectionId: saved.id, afterCreate: true));
      }
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_isEdit ? 'Edit connection' : 'Connect a database')),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(Space.xl),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _StepIndicator(steps: _steps, current: _step),
                      const SizedBox(height: Space.xl),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        child: KeyedSubtree(key: ValueKey(_step), child: _stepContent()),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          _footer(),
        ],
      ),
    );
  }

  Widget _stepContent() => switch (_step) {
    0 => _chooseType(),
    _ => _details(),
  };

  Widget _chooseType() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _StepTitle('Choose your database', 'Select the engine you want to connect to.'),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 520 ? 2 : 1;
            final width = (constraints.maxWidth - Space.md * (columns - 1)) / columns;
            return Wrap(
              spacing: Space.md,
              runSpacing: Space.md,
              children: [
                for (final type in [DbType.mysql, DbType.mssql, DbType.postgresql, DbType.mongodb])
                  SizedBox(
                    width: width,
                    child: DbSelectCard(type: type, selected: _type == type, onTap: () => _selectType(type)),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: Space.xl),
        Row(
          children: [
            const Expanded(child: Divider()),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.md),
              child: Text('or', style: TextStyle(color: AppColors.of(context).muted)),
            ),
            const Expanded(child: Divider()),
          ],
        ),
        const SizedBox(height: Space.lg),
        OutlinedButton.icon(
          onPressed: _uploading ? null : _uploadFile,
          style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: Space.lg)),
          icon: _uploading
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : Icon(DbType.file.icon, color: DbType.file.brandColor),
          label: Text(_uploading ? 'Uploading…' : 'Upload a CSV or Excel file'),
        ),
        const SizedBox(height: Space.sm),
        Text(
          'Each CSV or Excel sheet becomes a table you can ask questions about. '
          'The file is stored encrypted (max 10 MB). First row = column names.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.of(context).muted, fontSize: 12),
        ),
        if (_error != null) ...[const SizedBox(height: Space.md), StatusBanner(_error!)],
      ],
    );
  }

  Widget _details() {
    final hostField = AppTextField(
      controller: _host,
      label: _isMongo && _useSrv ? 'Cluster host' : 'Host',
      hint: _isMongo && _useSrv ? 'cluster0.abcde.mongodb.net' : 'db.example.com',
      validator: Validators.host,
    );
    final portField = AppTextField(
      controller: _port,
      label: 'Port',
      enabled: !(_isMongo && _useSrv),
      keyboardType: TextInputType.number,
      validator: Validators.port,
    );

    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _StepTitle('Connection credentials', 'Enter how to connect to your ${_type!.fullName} database.'),
          AppTextField(
            controller: _name,
            label: 'Connection name',
            hint: 'e.g. Production analytics',
            validator: (v) => Validators.required(v, 'Connection name'),
          ),
          formGap,
          LayoutBuilder(
            builder: (context, constraints) => constraints.maxWidth >= 480
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 3, child: hostField),
                      const SizedBox(width: Space.md),
                      Expanded(child: portField),
                    ],
                  )
                : Column(children: [hostField, formGap, portField]),
          ),
          formGap,
          AppTextField(
            controller: _database,
            label: 'Database name',
            validator: (v) => Validators.required(v, 'Database name'),
          ),
          formGap,
          AppTextField(
            controller: _username,
            label: _isMongo ? 'Username (optional)' : 'Username',
            helper: 'A read-only database user is strongly recommended.',
            validator: _isMongo ? null : (v) => Validators.required(v, 'Username'),
            autofillHints: const [AutofillHints.username],
          ),
          formGap,
          AppTextField(
            controller: _password,
            label: 'Password',
            password: true,
            helper: _isEdit && widget.existing!.hasPassword
                ? 'Leave blank to keep the saved password.'
                : 'Stored encrypted on the server and never shown again.',
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: Space.xl),
          Text('Security & options', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: Space.sm),
          _Toggle(
            title: 'Require SSL/TLS',
            subtitle: 'Encrypt traffic between the server and your database.',
            value: _useSsl,
            onChanged: (v) => setState(() => _useSsl = v),
          ),
          if (_isMongo) ...[
            _Toggle(
              title: 'Use DNS seed list (mongodb+srv)',
              subtitle: 'Required for MongoDB Atlas clusters.',
              value: _useSrv,
              onChanged: (v) => setState(() => _useSrv = v),
            ),
            formGap,
            AppTextField(controller: _authSource, label: 'Authentication database (optional)', hint: 'admin'),
          ],
          _Toggle(
            title: 'Connect through an SSH tunnel',
            subtitle: 'For databases only reachable via a jump / bastion server.',
            value: _useSsh,
            onChanged: (v) => setState(() {
              _useSsh = v;
              if (v) _useSrv = false;
            }),
          ),
          if (_useSsh) ..._sshFields(),
          const SizedBox(height: Space.md),
          if (_testing) ...[
            const StatusBanner('Connecting to your database…', tone: BannerTone.info),
            const SizedBox(height: Space.md),
          ] else if (_testResult case final result?) ...[
            result.ok
                ? StatusBanner.success(result.message, title: 'Connection verified')
                : StatusBanner(result.message, title: 'Connection failed'),
            if (!result.ok) ...[
              const SizedBox(height: Space.sm),
              Text(
                'Check host, port and credentials, and ensure the server has network access.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: Space.xs),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(Icons.arrow_forward, size: 16),
                  label: const Text('Save anyway without verifying'),
                  onPressed: _saving ? null : _save,
                ),
              ),
            ],
            const SizedBox(height: Space.md),
          ],
          if (_error != null) ...[
            StatusBanner(_error!),
            const SizedBox(height: Space.md),
          ],
          Align(
            alignment: Alignment.centerLeft,
            child: AppButton.secondary(
              label: 'Test connection',
              icon: Icons.network_check,
              loading: _testing,
              onPressed: _canTest && !_saving ? _test : null,
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _sshFields() {
    final existing = widget.existing;
    final hasSecret = existing != null && (existing.hasSshPassword || existing.hasSshKey);
    return [
      formGap,
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 3,
            child: AppTextField(
              controller: _sshHost,
              label: 'SSH host',
              hint: 'bastion.example.com',
              validator: (v) => _useSsh ? Validators.host(v) : null,
            ),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: AppTextField(
              controller: _sshPort,
              label: 'SSH port',
              keyboardType: TextInputType.number,
              validator: (v) => _useSsh ? Validators.port(v) : null,
            ),
          ),
        ],
      ),
      formGap,
      AppTextField(
        controller: _sshUser,
        label: 'SSH username',
        validator: (v) => _useSsh ? Validators.required(v, 'SSH username') : null,
      ),
      formGap,
      AppTextField(
        controller: _sshPassword,
        label: 'SSH password',
        password: true,
        helper: hasSecret ? 'Leave blank to keep the saved password / key.' : 'Or paste a private key below.',
        onChanged: (_) => setState(() {}),
      ),
      formGap,
      TextFormField(
        controller: _sshKey,
        minLines: 2,
        maxLines: 5,
        style: monoFont.copyWith(fontSize: 11),
        decoration: const InputDecoration(
          labelText: 'SSH private key (optional)',
          hintText: '-----BEGIN OPENSSH PRIVATE KEY-----',
          helperText: 'OpenSSH or PEM format without a passphrase. Stored encrypted.',
        ),
        onChanged: (_) => setState(() {}),
        validator: (_) => _useSsh &&
                !hasSecret &&
                _sshPassword.text.isEmpty &&
                _sshKey.text.trim().isEmpty
            ? 'Enter an SSH password or private key'
            : null,
      ),
      if (existing?.sshHostKey.isNotEmpty ?? false) ...[
        const SizedBox(height: Space.sm),
        Text(
          'Trusted server key: ${existing!.sshHostKey}',
          style: TextStyle(fontSize: 11, color: AppColors.of(context).muted),
        ),
      ],
    ];
  }

  Widget _footer() {
    final app = AppColors.of(context);
    final last = _step == _steps.length - 1;
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border(top: BorderSide(color: app.border)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: Space.xl, vertical: Space.md),
      child: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Row(
              children: [
                if (_step > 0)
                  AppButton.secondary(
                    label: 'Back',
                    icon: Icons.arrow_back,
                    onPressed: (_saving || _testing) ? null : _back,
                  ),
                const Spacer(),
                if (!last)
                  AppButton(
                    label: 'Continue',
                    onPressed: _step == 0 && _type == null ? null : _next,
                  )
                else
                  AppButton(
                    label: _isEdit ? 'Save changes' : 'Connect & Save',
                    icon: Icons.check,
                    loading: _testing || _saving,
                    onPressed: _connectAndSave,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StepIndicator extends StatelessWidget {
  final List<String> steps;
  final int current;

  const _StepIndicator({required this.steps, required this.current});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final app = AppColors.of(context);
    return Row(
      children: [
        for (var i = 0; i < steps.length; i++) ...[
          if (i > 0)
            Expanded(
              child: Container(
                height: 1,
                margin: const EdgeInsets.symmetric(horizontal: Space.sm),
                color: app.border,
              ),
            ),
          Semantics(
            label: 'Step ${i + 1} of ${steps.length}: ${steps[i]}${i == current ? ', current' : ''}',
            child: Row(
              children: [
                CircleAvatar(
                  radius: 12,
                  backgroundColor: i <= current ? theme.colorScheme.primary : app.border,
                  child: i < current
                      ? Icon(Icons.check, size: 14, color: theme.colorScheme.onPrimary)
                      : Text(
                          '${i + 1}',
                          style: TextStyle(fontSize: 12, color: i == current ? theme.colorScheme.onPrimary : app.muted),
                        ),
                ),
                if (MediaQuery.sizeOf(context).width >= 480) ...[
                  const SizedBox(width: Space.sm),
                  Text(steps[i], style: theme.textTheme.labelLarge?.copyWith(color: i == current ? null : app.muted)),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _StepTitle extends StatelessWidget {
  final String title;
  final String subtitle;

  const _StepTitle(this.title, this.subtitle);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.textTheme.titleLarge),
          const SizedBox(height: Space.xs),
          Text(subtitle, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}

class _Toggle extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _Toggle({required this.title, required this.subtitle, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      subtitle: Text(subtitle),
      value: value,
      onChanged: onChanged,
    );
  }
}
