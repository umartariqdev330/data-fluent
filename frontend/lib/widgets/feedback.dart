import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'app_button.dart';

/// Toast-style snackbar with an optional action (e.g. Retry).
void showToast(
  BuildContext context,
  String message, {
  bool error = false,
  String? actionLabel,
  VoidCallback? onAction,
}) {
  final colors = Theme.of(context).colorScheme;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              error ? Icons.error_outline : Icons.check_circle_outline,
              size: 18,
              color: error ? colors.onError : colors.onInverseSurface,
            ),
            const SizedBox(width: Space.sm),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: error ? colors.error : null,
        action: actionLabel == null
            ? null
            : SnackBarAction(
                label: actionLabel,
                onPressed: onAction ?? () {},
                textColor: error ? colors.onError : null,
              ),
      ),
    );
}

/// Confirmation for destructive actions. Returns true when confirmed.
Future<bool> confirmDestructive(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Delete',
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 400), child: Text(message)),
      actions: [
        AppButton.secondary(label: 'Cancel', onPressed: () => Navigator.pop(context, false)),
        AppButton(label: confirmLabel, variant: ButtonVariant.danger, onPressed: () => Navigator.pop(context, true)),
      ],
    ),
  );
  return confirmed ?? false;
}

enum BannerTone { error, success, info }

/// Inline message box for forms and panels.
class StatusBanner extends StatelessWidget {
  final String message;
  final BannerTone tone;
  final String? title;

  const StatusBanner(this.message, {super.key, this.tone = BannerTone.error, this.title});

  const StatusBanner.success(this.message, {super.key, this.title}) : tone = BannerTone.success;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final app = AppColors.of(context);
    final (color, icon) = switch (tone) {
      BannerTone.error => (colors.error, Icons.error_outline),
      BannerTone.success => (app.success, Icons.check_circle_outline),
      BannerTone.info => (colors.primary, Icons.info_outline),
    };
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          border: Border.all(color: color.withValues(alpha: 0.3)),
          borderRadius: Radii.small,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 18),
            const SizedBox(width: Space.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (title != null)
                    Text(
                      title!,
                      style: TextStyle(fontWeight: FontWeight.w600, color: color),
                    ),
                  Text(message),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  const EmptyState({super.key, required this.icon, required this.title, required this.message, this.action});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Space.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.of(context).tint,
                  border: Border.all(color: theme.colorScheme.primary.withValues(alpha: 0.18), width: 6),
                ),
                child: Center(
                  child: Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      gradient: Brand.gradient,
                      shape: BoxShape.circle,
                      boxShadow: [BoxShadow(color: Brand.orange.withValues(alpha: 0.35), blurRadius: 16, offset: const Offset(0, 6))],
                    ),
                    child: Icon(icon, size: 26, color: Colors.white),
                  ),
                ),
              ),
              const SizedBox(height: Space.xl),
              Text(title, style: theme.textTheme.titleLarge, textAlign: TextAlign.center),
              const SizedBox(height: Space.xs),
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
              if (action != null) ...[const SizedBox(height: Space.lg), action!],
            ],
          ),
        ),
      ),
    );
  }
}

/// Failed load with a retry button.
class ErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const ErrorState({super.key, required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: Icons.cloud_off_outlined,
      title: 'Something went wrong',
      message: message,
      action: AppButton.secondary(label: 'Try again', icon: Icons.refresh, onPressed: onRetry),
    );
  }
}
