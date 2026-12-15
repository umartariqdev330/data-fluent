import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

const appName = 'DataFluent';
const appTagline = 'Chat with your databases in plain English';
const reportFilePrefix = 'datafluent-report';
const logoAsset = 'assets/images/app_logo.png';

/// DataFluent mark: chat + data icon on the orange gradient tile, with an optional wordmark.
/// Use [onBrand] when the logo sits on an orange background (white wordmark, glassy tile).
class AppLogo extends StatelessWidget {
  final double size;
  final bool showName;
  final bool onBrand;

  const AppLogo({super.key, this.size = 32, this.showName = true, this.onBrand = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final wordColor = onBrand
        ? Colors.white
        : theme.brightness == Brightness.light
        ? Brand.orangeDark
        : theme.colorScheme.primary;
    final iconColor = onBrand ? Colors.white : Colors.white;
    return Semantics(
      label: '$appName logo',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              gradient: onBrand ? null : Brand.gradient,
              color: onBrand ? Colors.white.withValues(alpha: 0.2) : null,
              borderRadius: BorderRadius.circular(size * 0.3),
              border: onBrand ? Border.all(color: Colors.white.withValues(alpha: 0.45)) : null,
              boxShadow: onBrand
                  ? null
                  : [BoxShadow(color: Brand.orange.withValues(alpha: 0.35), blurRadius: size * 0.4, offset: Offset(0, size * 0.1))],
            ),
            child: Icon(Icons.forum_rounded, color: iconColor, size: size * 0.52),
          ),
          if (showName) ...[
            SizedBox(width: size * 0.3),
            ExcludeSemantics(
              child: Text(
                appName,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontSize: size * 0.58,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.2,
                  color: wordColor,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}