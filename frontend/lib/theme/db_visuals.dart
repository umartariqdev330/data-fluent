import 'package:flutter/material.dart';

import '../models/db_connection.dart';

/// Icon, accent colour and description for each database engine (UI-only data).
/// Accents are warm on purpose: the app has no blue.
extension DbTypeVisuals on DbType {
  IconData get icon => switch (this) {
    DbType.mysql => Icons.storage_rounded,
    DbType.postgresql => Icons.view_in_ar_rounded,
    DbType.mssql => Icons.dns_rounded,
    DbType.mongodb => Icons.eco_rounded,
    DbType.file => Icons.table_view_rounded,
  };

  Color get brandColor => switch (this) {
    DbType.mysql => const Color(0xFFEA580C),
    DbType.postgresql => const Color(0xFFB45309),
    DbType.mssql => const Color(0xFFDC2626),
    DbType.mongodb => const Color(0xFF16A34A),
    DbType.file => const Color(0xFF65A30D),
  };

  String get fullName => this == DbType.mssql ? 'Microsoft SQL Server' : label;

  String get description => switch (this) {
    DbType.mysql => 'Popular open-source relational database.',
    DbType.postgresql => 'Advanced open-source SQL database.',
    DbType.mssql => "Microsoft's enterprise SQL database.",
    DbType.mongodb => 'Document database with flexible JSON schemas.',
    DbType.file => 'Spreadsheet data uploaded as a CSV or Excel file.',
  };

  bool get isSql => this != DbType.mongodb;
}
