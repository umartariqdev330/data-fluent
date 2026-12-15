import 'package:flutter/material.dart';

import '../main.dart';
import '../models/db_connection.dart';
import '../state/preferences.dart';
import '../theme/app_theme.dart';
import '../theme/db_visuals.dart';
import '../widgets/app_button.dart';
import '../widgets/app_logo.dart';
/// First-launch walkthrough: what the app does, what it connects to, and how data stays private.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _pages = PageController();
  int _index = 0;
  static const _slideCount = 3;
  bool get _isLast => _index == _slideCount - 1;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    await Preferences.instance.completeOnboarding();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 350),
        pageBuilder: (_, _, _) => const AuthGate(),
        transitionsBuilder: (_, animation, _, child) => FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  void _go(int page) =>
      _pages.animateToPage(page, duration: const Duration(milliseconds: 420), curve: Curves.easeOutCubic);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final slides = [
      _Slide(
        art: const _WelcomeArt(),
        eyebrow: 'Welcome to $appName',
        title: 'Ask your data anything',
        body: 'Type a question the way you would ask a colleague. $appName finds the answer in your database '
            'and explains it with tables and charts.',
      ),
      _Slide(
        art: const _EnginesArt(),
        eyebrow: 'Connect in a minute',
        title: 'Your databases and spreadsheets',
        body: 'MySQL, PostgreSQL, SQL Server, MongoDB, or just upload a CSV or Excel file. '
            'Pick the tables you want $appName to know about.',
      ),
      const _Slide(
        art: _PrivacyArt(),
        eyebrow: 'Private by design',
        title: 'Your records stay yours',
        body: 'Queries are read-only and checked before they run. The AI only sees your table structure, '
            'never the rows themselves.',
      ),
    ];

    return Scaffold(
      body: Stack(
        children: [
          // Soft orange wash behind the artwork.
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: MediaQuery.sizeOf(context).height * 0.5,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [theme.colorScheme.primary.withValues(alpha: 0.14), theme.scaffoldBackgroundColor],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(Space.xl, Space.md, Space.md, 0),
                  child: Row(
                    children: [
                      const AppLogo(size: 30),
                      const Spacer(),
                      AnimatedOpacity(
                        opacity: _isLast ? 0 : 1,
                        duration: const Duration(milliseconds: 200),
                        child: IgnorePointer(
                          ignoring: _isLast,
                          child: TextButton(onPressed: _finish, child: const Text('Skip')),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: PageView(
                    controller: _pages,
                    onPageChanged: (i) => setState(() => _index = i),
                    children: slides,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(Space.xl, Space.sm, Space.xl, Space.xl),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Row(
                      children: [
                        for (var i = 0; i < _slideCount; i++)
                          GestureDetector(
                            onTap: () => _go(i),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 250),
                              margin: const EdgeInsets.only(right: 6),
                              width: i == _index ? 28 : 8,
                              height: 8,
                              decoration: BoxDecoration(
                                gradient: i == _index ? Brand.gradient : null,
                                color: i == _index ? null : AppColors.of(context).border,
                                borderRadius: Radii.pill,
                              ),
                            ),
                          ),
                        const Spacer(),
                        if (_index > 0)
                          IconButton(
                            tooltip: 'Back',
                            onPressed: () => _go(_index - 1),
                            icon: const Icon(Icons.arrow_back_rounded),
                          ),
                        const SizedBox(width: Space.xs),
                        AppButton(
                          label: _isLast ? 'Get started' : 'Next',
                          icon: _isLast ? Icons.rocket_launch_rounded : Icons.arrow_forward_rounded,
                          onPressed: _isLast ? _finish : () => _go(_index + 1),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One page: artwork on top, then an eyebrow label, a headline and a short paragraph.
class _Slide extends StatelessWidget {
  final Widget art;
  final String eyebrow;
  final String title;
  final String body;

  const _Slide({required this.art, required this.eyebrow, required this.title, required this.body});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: Space.xl),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SizedBox(height: Space.lg),
                  art,
                  const SizedBox(height: Space.xxl),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                    decoration: BoxDecoration(color: theme.colorScheme.primaryContainer, borderRadius: Radii.pill),
                    child: Text(
                      eyebrow.toUpperCase(),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.1,
                        color: theme.colorScheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                  const SizedBox(height: Space.md),
                  Text(title, textAlign: TextAlign.center, style: theme.textTheme.headlineMedium),
                  const SizedBox(height: Space.md),
                  Text(
                    body,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant, height: 1.55),
                  ),
                  const SizedBox(height: Space.lg),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A sample question and a bar-chart answer on an orange card.
class _WelcomeArt extends StatelessWidget {
  const _WelcomeArt();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: 340,
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        gradient: Brand.gradient,
        borderRadius: Radii.xlarge,
        boxShadow: [BoxShadow(color: Brand.orange.withValues(alpha: 0.35), blurRadius: 36, offset: const Offset(0, 16))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.22), borderRadius: Radii.medium),
              child: const Text(
                'Sales by city this month?',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13),
              ),
            ),
          ),
          const SizedBox(height: Space.md),
          Container(
            padding: const EdgeInsets.all(Space.md),
            decoration: BoxDecoration(color: theme.colorScheme.surface, borderRadius: Radii.medium),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Lahore is ahead by 24%.', style: theme.textTheme.titleSmall),
                const SizedBox(height: Space.md),
                SizedBox(
                  height: 84,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final (city, h) in const [('LHR', 1.0), ('KHI', 0.76), ('ISB', 0.58), ('FSD', 0.4), ('MUL', 0.3)])
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 5),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Flexible(
                                  child: FractionallySizedBox(
                                    heightFactor: h,
                                    child: Container(
                                      decoration: const BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.bottomCenter,
                                          end: Alignment.topCenter,
                                          colors: [Brand.orangeDeep, Color(0xFFFDBA74)],
                                        ),
                                        borderRadius: BorderRadius.vertical(top: Radius.circular(6)),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(city, style: TextStyle(fontSize: 9.5, color: AppColors.of(context).muted)),
                              ],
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
    );
  }
}

/// The supported engines arranged as tiles around the app logo.
class _EnginesArt extends StatelessWidget {
  const _EnginesArt();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final app = AppColors.of(context);
    return Column(
      children: [
        const AppLogo(size: 64, showName: false),
        const SizedBox(height: Space.lg),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [
            for (final type in DbType.values)
              Container(
                width: 104,
                padding: const EdgeInsets.symmetric(vertical: Space.md),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: Radii.large,
                  border: Border.all(color: app.border),
                  boxShadow: app.cardShadow,
                ),
                child: Column(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: type.brandColor.withValues(alpha: 0.12),
                        borderRadius: Radii.small,
                      ),
                      child: Icon(type.icon, color: type.brandColor, size: 22),
                    ),
                    const SizedBox(height: Space.sm),
                    Text(type.label, style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// A shield with the three privacy guarantees.
class _PrivacyArt extends StatelessWidget {
  const _PrivacyArt();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final app = AppColors.of(context);
    return Column(
      children: [
        Container(
          width: 120,
          height: 120,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: app.tint,
            border: Border.all(color: theme.colorScheme.primary.withValues(alpha: 0.2), width: 10),
          ),
          child: Center(
            child: Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                gradient: Brand.gradient,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: Brand.orange.withValues(alpha: 0.4), blurRadius: 24, offset: const Offset(0, 8))],
              ),
              child: const Icon(Icons.shield_rounded, color: Colors.white, size: 36),
            ),
          ),
        ),
        const SizedBox(height: Space.xl),
        for (final (icon, text) in const [
          (Icons.visibility_off_outlined, 'Rows never leave your database for the AI'),
          (Icons.rule_rounded, 'Only read-only queries are allowed to run'),
          (Icons.key_outlined, 'Passwords are stored encrypted'),
        ])
          Container(
            margin: const EdgeInsets.only(bottom: Space.sm),
            padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: Radii.medium,
              border: Border.all(color: app.border),
            ),
            child: Row(
              children: [
                Icon(icon, size: 20, color: theme.colorScheme.primary),
                const SizedBox(width: Space.md),
                Expanded(child: Text(text, style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600))),
                Icon(Icons.check_rounded, size: 18, color: app.success),
              ],
            ),
          ),
      ],
    );
  }
}
