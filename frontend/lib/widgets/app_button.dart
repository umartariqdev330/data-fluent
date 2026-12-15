import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

enum ButtonVariant { primary, secondary, danger }

/// Primary (orange gradient) / secondary (outlined) / danger button with a built-in loading state.
/// While [loading] the button is disabled, which prevents duplicate submissions.
class AppButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;
  final ButtonVariant variant;
  final bool expand;

  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.variant = ButtonVariant.primary,
    this.expand = false,
  });

  const AppButton.secondary({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.expand = false,
  }) : variant = ButtonVariant.secondary;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final spinnerColor = switch (variant) {
      ButtonVariant.secondary => colors.primary,
      ButtonVariant.danger => colors.onError,
      ButtonVariant.primary => Colors.white,
    };
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (loading)
          SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: spinnerColor))
        else if (icon != null)
          Icon(icon, size: 19),
        if (loading || icon != null) const SizedBox(width: 8),
        Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
      ],
    );
    final onTap = loading ? null : onPressed;

    final button = switch (variant) {
      ButtonVariant.primary => _GradientButton(onPressed: onTap, child: content),
      ButtonVariant.secondary => OutlinedButton(onPressed: onTap, child: content),
      ButtonVariant.danger => FilledButton(
        onPressed: onTap,
        style: FilledButton.styleFrom(backgroundColor: colors.error, foregroundColor: colors.onError),
        child: content,
      ),
    };
    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}

/// A filled button painted with the brand gradient and a soft orange glow.
class _GradientButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final Widget child;

  const _GradientButton({required this.onPressed, required this.child});

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      decoration: BoxDecoration(
        gradient: enabled ? Brand.gradient : null,
        color: enabled ? null : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.1),
        borderRadius: Radii.medium,
        boxShadow: enabled
            ? [BoxShadow(color: Brand.orange.withValues(alpha: 0.32), blurRadius: 16, offset: const Offset(0, 6))]
            : null,
      ),
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: Colors.transparent,
          disabledBackgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          foregroundColor: Colors.white,
        ),
        child: child,
      ),
    );
  }
}
