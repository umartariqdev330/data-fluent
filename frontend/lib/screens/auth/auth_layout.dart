import 'package:flutter/material.dart';

import '../../models/db_connection.dart';
import '../../theme/app_theme.dart';
import '../../theme/db_visuals.dart';
import '../../widgets/app_logo.dart';

/// Shared responsive frame for login, signup, and password reset.
/// Phones get an orange hero header with the form card lifted over it;
/// wide screens get an orange showcase panel beside the form.
class AuthLayout extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget child;

  const AuthLayout({super.key, required this.title, required this.subtitle, required this.child});

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 960;
    final theme = Theme.of(context);

    final form = AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: Space.xs),
          Text(
            subtitle,
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant, height: 1.45),
          ),
          const SizedBox(height: Space.xl),
          child,
        ],
      ),
    );

    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            const Expanded(flex: 11, child: _ShowcasePanel()),
            Expanded(
              flex: 10,
              child: SafeArea(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 48, vertical: Space.xxl),
                    child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: form),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      body: SingleChildScrollView(
        child: Column(
          children: [
            const _PhoneHero(),
            Transform.translate(
              offset: const Offset(0, -36),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(Space.xl, Space.xl + 4, Space.xl, Space.xl),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        borderRadius: Radii.xlarge,
                        border: Border.all(color: AppColors.of(context).border),
                        boxShadow: [
                          BoxShadow(
                            color: Brand.ember.withValues(alpha: theme.brightness == Brightness.dark ? 0.3 : 0.12),
                            blurRadius: 40,
                            offset: const Offset(0, 16),
                          ),
                        ],
                      ),
                      child: form,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Orange gradient header on phones: logo, a one-line promise and decorative circles.
class _PhoneHero extends StatelessWidget {
  const _PhoneHero();

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(36)),
      child: Container(
        width: double.infinity,
        decoration: const BoxDecoration(gradient: Brand.gradient),
        child: Stack(
          children: [
            const _Bubble(size: 180, top: -60, right: -40, alpha: 0.14),
            const _Bubble(size: 110, top: 70, left: -36, alpha: 0.10),
            Container(
              width: double.infinity,
              padding: EdgeInsets.fromLTRB(Space.xl, top + Space.xl, Space.xl, 64),
              child: Column(
                children: [
                  const AppLogo(size: 52, showName: false, onBrand: true),
                  const SizedBox(height: Space.md),
                  const Text(
                    appName,
                    style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: 1),
                  ),
                  const SizedBox(height: Space.xs),
                  Text(
                    'Ask your database anything, in plain words.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 14, fontWeight: FontWeight.w500),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  final double size;
  final double? top;
  final double? left;
  final double? right;
  final double? bottom;
  final double alpha;

  const _Bubble({required this.size, this.top, this.left, this.right, this.bottom, required this.alpha});

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: top,
      left: left,
      right: right,
      bottom: bottom,
      child: IgnorePointer(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: alpha)),
        ),
      ),
    );
  }
}

/// Wide-screen panel: what the app does, a sample conversation and the privacy promise.
class _ShowcasePanel extends StatelessWidget {
  const _ShowcasePanel();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(gradient: Brand.gradient),
      child: Stack(
        children: [
          const _Bubble(size: 420, top: -160, right: -140, alpha: 0.10),
          const _Bubble(size: 260, bottom: -90, left: -80, alpha: 0.10),
          // Scrolls instead of overflowing on short windows; the spacers still share any extra height.
          LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 56, vertical: 48),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight - 96),
                child: IntrinsicHeight(child: _content(context)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _content(BuildContext context) {
    final theme = Theme.of(context);
    final soft = Colors.white.withValues(alpha: 0.88);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const AppLogo(size: 40, onBrand: true),
        const Spacer(),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 500),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Your data has answers.\nJust ask.',
                style: theme.textTheme.headlineLarge?.copyWith(color: Colors.white, height: 1.15, fontSize: 40),
              ),
              const SizedBox(height: Space.md),
              Text(
                'Connect a database or upload a spreadsheet, then ask questions in English or Urdu. '
                '$appName writes a safe, read-only query and explains the result with tables and charts.',
                style: TextStyle(color: soft, fontSize: 15.5, height: 1.55),
              ),
              const SizedBox(height: Space.xl + 4),
              const _SampleChat(),
              const SizedBox(height: Space.xl + 4),
              const _Promise(icon: Icons.shield_outlined, text: 'Read-only: every query is checked before it runs'),
              const SizedBox(height: Space.sm + 2),
              const _Promise(icon: Icons.lock_outline_rounded, text: 'Your records never go to the AI, only the schema'),
              const SizedBox(height: Space.sm + 2),
              const _Promise(icon: Icons.insights_rounded, text: 'Charts, PDF and Excel reports in one tap'),
            ],
          ),
        ),
        const Spacer(),
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [
            for (final type in DbType.values)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: Radii.pill,
                  border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(type.icon, size: 14, color: Colors.white),
                    const SizedBox(width: 6),
                    Text(
                      type.label,
                      style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// A miniature question-and-answer exchange that shows what the product does.
class _SampleChat extends StatelessWidget {
  const _SampleChat();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.22),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(18),
                topRight: Radius.circular(18),
                bottomLeft: Radius.circular(18),
                bottomRight: Radius.circular(4),
              ),
            ),
            child: const Text(
              'Which 3 products sold the most last month?',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13),
            ),
          ),
        ),
        const SizedBox(height: Space.sm),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(4),
              topRight: Radius.circular(18),
              bottomLeft: Radius.circular(18),
              bottomRight: Radius.circular(18),
            ),
            boxShadow: [BoxShadow(color: Brand.ember.withValues(alpha: 0.25), blurRadius: 24, offset: const Offset(0, 10))],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const AppLogo(size: 30, showName: false),
              const SizedBox(width: Space.sm + 2),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      appName,
                      style: const TextStyle(color: Color(0xFF1C1917), fontWeight: FontWeight.w800, fontSize: 12.5),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'Chai Masala led with 1,240 units, then Basmati Rice (980) and Desi Ghee (760).',
                      style: TextStyle(color: Color(0xFF44403C), fontSize: 12.5, height: 1.4),
                    ),
                    const SizedBox(height: Space.sm),
                    for (final (label, value) in const [('Chai Masala', 1.0), ('Basmati Rice', 0.79), ('Desi Ghee', 0.61)])
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 86,
                              child: Text(label, style: const TextStyle(fontSize: 11, color: Color(0xFF78716C))),
                            ),
                            Expanded(
                              child: ClipRRect(
                                borderRadius: Radii.pill,
                                child: LinearProgressIndicator(
                                  value: value,
                                  minHeight: 7,
                                  backgroundColor: Brand.orangeSoft,
                                  color: Brand.orange,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Promise extends StatelessWidget {
  final IconData icon;
  final String text;

  const _Promise({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.2), shape: BoxShape.circle),
          child: Icon(icon, size: 16, color: Colors.white),
        ),
        const SizedBox(width: Space.md),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 14),
          ),
        ),
      ],
    );
  }
}
