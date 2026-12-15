import 'package:flutter/material.dart';

import '../services/api_client.dart';
import '../theme/app_theme.dart';
import 'feedback.dart';
import 'page_layout.dart';
import 'skeleton.dart';

/// Shows skeletons while [future] loads, an error with Retry if it fails, then [builder]'s content.
class AsyncBody<T> extends StatelessWidget {
  final Future<T> future;
  final VoidCallback onRetry;
  final Widget Function(BuildContext context, T data) builder;
  final double maxWidth;

  const AsyncBody({
    super.key,
    required this.future,
    required this.onRetry,
    required this.builder,
    this.maxWidth = 720,
  });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<T>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return PageBody(
            maxWidth: maxWidth,
            children: const [SkeletonCard(), SizedBox(height: Space.md), SkeletonCard()],
          );
        }
        if (snapshot.hasError) {
          final error = snapshot.error;
          return ErrorState(message: error is ApiException ? error.message : 'Something went wrong.', onRetry: onRetry);
        }
        return builder(context, snapshot.data as T);
      },
    );
  }
}

/// Runs [action], then shows [done] or the API error as a toast. Returns whether it succeeded.
Future<bool> runWithToast(BuildContext context, Future<void> Function() action, String done) async {
  try {
    await action();
    if (context.mounted && done.isNotEmpty) showToast(context, done);
    return true;
  } on ApiException catch (e) {
    if (context.mounted) showToast(context, e.message, error: true);
    return false;
  }
}
