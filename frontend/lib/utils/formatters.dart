String _two(int n) => n.toString().padLeft(2, '0');

/// "just now", "5m ago", "3h ago", "2d ago", or a date for older values.
String timeAgo(DateTime date, {DateTime? now}) {
  final diff = (now ?? DateTime.now()).difference(date);
  if (diff.inMinutes < 1) return 'just now';
  if (diff.inHours < 1) return '${diff.inMinutes}m ago';
  if (diff.inDays < 1) return '${diff.inHours}h ago';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  return shortDate(date);
}

String shortDate(DateTime date) {
  final local = date.toLocal();
  return '${local.year}-${_two(local.month)}-${_two(local.day)}';
}

String clockTime(DateTime date) {
  final local = date.toLocal();
  return '${_two(local.hour)}:${_two(local.minute)}';
}

String plural(int count, String noun) => '$count $noun${count == 1 ? '' : 's'}';
