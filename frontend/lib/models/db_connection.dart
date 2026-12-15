enum DbType {
  mysql('mysql', 'MySQL', 3306),
  postgresql('postgresql', 'PostgreSQL', 5432),
  mssql('mssql', 'SQL Server', 1433),
  mongodb('mongodb', 'MongoDB', 27017),

  /// An uploaded CSV/Excel file (stored encrypted on the server).
  file('file', 'CSV / Excel', 0);

  final String value;
  final String label;
  final int defaultPort;

  const DbType(this.value, this.label, this.defaultPort);

  static DbType fromValue(String value) =>
      DbType.values.firstWhere((type) => type.value == value, orElse: () => DbType.postgresql);

  /// Database engines a user connects to with the form (files are uploaded instead).
  static const servers = [mysql, postgresql, mssql, mongodb];
}

class DbConnection {
  final String id;
  final String name;
  final DbType dbType;
  final String host;
  final int port;
  final String databaseName;
  final String username;
  final bool hasPassword;
  final bool useSsl;
  final bool useSrv;
  final String authSource;

  /// Tables/collections the app may use; empty means all of them.
  final List<String> allowedTables;
  final Map<String, String> tableDescriptions;
  final Map<String, Map<String, String>> columnDescriptions;
  final SchemaLimits limits;
  final DateTime? lastTestedAt;
  final bool? lastTestOk;

  /// SSH tunnel settings (secrets are never returned by the server).
  final bool sshEnabled;
  final String sshHost;
  final int sshPort;
  final String sshUsername;
  final bool hasSshPassword;
  final bool hasSshKey;
  final String sshHostKey;

  /// Uploaded files: the original file name.
  final String originalFileName;

  /// "owner", or the team role ("admin", "analyst", "viewer") on someone else's database.
  final String accessRole;
  final String ownerName;

  const DbConnection({
    required this.id,
    required this.name,
    required this.dbType,
    required this.host,
    required this.port,
    required this.databaseName,
    required this.username,
    required this.hasPassword,
    required this.useSsl,
    required this.useSrv,
    required this.authSource,
    this.allowedTables = const [],
    this.tableDescriptions = const {},
    this.columnDescriptions = const {},
    this.limits = const SchemaLimits(),
    this.lastTestedAt,
    this.lastTestOk,
    this.sshEnabled = false,
    this.sshHost = '',
    this.sshPort = 22,
    this.sshUsername = '',
    this.hasSshPassword = false,
    this.hasSshKey = false,
    this.sshHostKey = '',
    this.originalFileName = '',
    this.accessRole = 'owner',
    this.ownerName = '',
  });

  factory DbConnection.fromJson(Map<String, dynamic> json) => DbConnection(
    id: json['_id'] as String,
    name: json['name'] as String,
    dbType: DbType.fromValue(json['db_type'] as String),
    host: json['host'] as String,
    port: json['port'] as int,
    databaseName: json['database_name'] as String,
    username: (json['username'] as String?) ?? '',
    hasPassword: (json['has_password'] as bool?) ?? false,
    useSsl: (json['use_ssl'] as bool?) ?? false,
    useSrv: (json['use_srv'] as bool?) ?? false,
    authSource: (json['auth_source'] as String?) ?? '',
    allowedTables: List<String>.from((json['allowed_tables'] as List?) ?? const []),
    tableDescriptions: (json['table_descriptions'] as Map?)?.map((k, v) => MapEntry(k.toString(), v.toString())) ?? const {},
    columnDescriptions: (json['column_descriptions'] as Map?)?.map((k, v) => MapEntry(
      k.toString(),
      (v as Map?)?.map((ck, cv) => MapEntry(ck.toString(), cv.toString())) ?? <String, String>{},
    )) ?? const {},
    limits: SchemaLimits.fromJson(json),
    lastTestedAt: DateTime.tryParse((json['last_tested_at'] as String?) ?? ''),
    lastTestOk: json['last_test_ok'] as bool?,
    sshEnabled: (json['ssh_enabled'] as bool?) ?? false,
    sshHost: (json['ssh_host'] as String?) ?? '',
    sshPort: (json['ssh_port'] as int?) ?? 22,
    sshUsername: (json['ssh_username'] as String?) ?? '',
    hasSshPassword: (json['has_ssh_password'] as bool?) ?? false,
    hasSshKey: (json['has_ssh_key'] as bool?) ?? false,
    sshHostKey: (json['ssh_host_key'] as String?) ?? '',
    originalFileName: (json['original_file_name'] as String?) ?? '',
    accessRole: (json['access_role'] as String?) ?? 'owner',
    ownerName: (json['owner_name'] as String?) ?? '',
  );

  String get address {
    if (dbType == DbType.file) return originalFileName.isNotEmpty ? originalFileName : databaseName;
    final target = useSrv ? '$host/$databaseName' : '$host:$port/$databaseName';
    return sshEnabled ? '$target via SSH $sshHost' : target;
  }

  bool get usesAllTables => allowedTables.isEmpty;

  bool get isShared => accessRole != 'owner';

  /// May edit, delete and choose tables (the owner or a team admin).
  bool get canManage => accessRole == 'owner' || accessRole == 'admin';

  /// May create reports, alerts and pins (everyone except viewers).
  bool get canCreate => accessRole != 'viewer';
}

/// How much schema the server reads and sends to the AI for a connection (user-tunable).
class SchemaLimits {
  static const tablesRange = (1, 1000);
  static const promptRange = (1, 200);
  static const sampleRange = (10, 500);

  final int maxSchemaTables;
  final int maxPromptTables;
  final int sampleSize;

  const SchemaLimits({this.maxSchemaTables = 200, this.maxPromptTables = 40, this.sampleSize = 50});

  factory SchemaLimits.fromJson(Map<String, dynamic> json) => SchemaLimits(
    maxSchemaTables: (json['max_schema_tables'] as int?) ?? 200,
    maxPromptTables: (json['max_prompt_tables'] as int?) ?? 40,
    sampleSize: (json['sample_size'] as int?) ?? 50,
  );

  Map<String, dynamic> toJson() => {
    'max_schema_tables': maxSchemaTables,
    'max_prompt_tables': maxPromptTables,
    'sample_size': sampleSize,
  };
}

/// Form values sent when creating, updating or testing a connection.
class ConnectionInput {
  final String name;
  final DbType dbType;
  final String host;
  final int port;
  final String databaseName;
  final String username;
  final String password;
  final bool useSsl;
  final bool useSrv;
  final String authSource;
  final SchemaLimits limits;
  final bool sshEnabled;
  final String sshHost;
  final int sshPort;
  final String sshUsername;
  final String sshPassword;
  final String sshPrivateKey;

  const ConnectionInput({
    required this.name,
    required this.dbType,
    required this.host,
    required this.port,
    required this.databaseName,
    required this.username,
    required this.password,
    required this.useSsl,
    required this.useSrv,
    required this.authSource,
    this.limits = const SchemaLimits(),
    this.sshEnabled = false,
    this.sshHost = '',
    this.sshPort = 22,
    this.sshUsername = '',
    this.sshPassword = '',
    this.sshPrivateKey = '',
  });

  Map<String, dynamic> toJson() => {
    'name': name,
    'db_type': dbType.value,
    'host': host,
    'port': port,
    'database_name': databaseName,
    'username': username,
    // A blank password on update keeps the stored one.
    'password': password,
    'use_ssl': useSsl,
    'use_srv': useSrv,
    'auth_source': authSource,
    ...limits.toJson(),
    'ssh_enabled': sshEnabled,
    'ssh_host': sshHost,
    'ssh_port': sshPort,
    'ssh_username': sshUsername,
    // Blank on update keeps the stored SSH password / key.
    'ssh_password': sshPassword,
    'ssh_private_key': sshPrivateKey,
  };
}
