import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Spacing scale used across the app.
abstract final class Space {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

abstract final class Radii {
  static const double sm = 10;
  static const double md = 16;
  static const double lg = 22;
  static const double xl = 28;

  static final BorderRadius small = BorderRadius.circular(sm);
  static final BorderRadius medium = BorderRadius.circular(md);
  static final BorderRadius large = BorderRadius.circular(lg);
  static final BorderRadius xlarge = BorderRadius.circular(xl);
  static final BorderRadius pill = BorderRadius.circular(999);
}

/// Layout breakpoints.
abstract final class Breakpoints {
  static const double compact = 600;
  static const double expanded = 1024;
}

const monoFont = TextStyle(fontFamily: 'monospace', fontFamilyFallback: ['Consolas', 'Menlo', 'Roboto Mono']);

/// Brand colours: warm orange on cream. There is deliberately no blue anywhere in the app.
abstract final class Brand {
  static const orange = Color(0xFFF97316); // bright, for gradients and highlights
  static const orangeDeep = Color(0xFFEA580C); // buttons and links (light theme)
  static const orangeDark = Color(0xFFC2410C); // text on light backgrounds
  static const orangeSoft = Color(0xFFFFEDD5);
  static const amber = Color(0xFFF59E0B);
  static const ember = Color(0xFF9A3412);

  /// The hero gradient used for headers, the chat button and the user's chat bubbles.
  static const gradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFFB923C), Color(0xFFF97316), Color(0xFFEA580C)],
  );

  static const sunsetGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFF59E0B), Color(0xFFF97316), Color(0xFFDC2626)],
  );

  /// Distinct warm colours for charts (no blues).
  static const chart = [
    Color(0xFFEA580C),
    Color(0xFFF59E0B),
    Color(0xFFDC2626),
    Color(0xFF16A34A),
    Color(0xFFA16207),
    Color(0xFFFB923C),
    Color(0xFF9A3412),
    Color(0xFFEAB308),
  ];

  /// Accent colours for icon tiles (settings, quick actions); all warm or green.
  static const tiles = [
    Color(0xFFEA580C),
    Color(0xFFF59E0B),
    Color(0xFFDC2626),
    Color(0xFF16A34A),
    Color(0xFFA16207),
    Color(0xFFDB2777),
    Color(0xFF9A3412),
    Color(0xFF65A30D),
  ];
}

/// Semantic colours that Material's ColorScheme doesn't cover.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  final Color success;
  final Color warning;
  final Color muted;
  final Color border;
  final Color codeBackground;
  final Color sidebar;

  /// A softly tinted surface for highlighted areas (selected items, hints, badges).
  final Color tint;

  /// Card shadow colour (warm, very light).
  final Color shadow;

  const AppColors({
    required this.success,
    required this.warning,
    required this.muted,
    required this.border,
    required this.codeBackground,
    required this.sidebar,
    required this.tint,
    required this.shadow,
  });

  static AppColors of(BuildContext context) => Theme.of(context).extension<AppColors>()!;

  /// The soft shadow under cards.
  List<BoxShadow> get cardShadow => [BoxShadow(color: shadow, blurRadius: 24, offset: const Offset(0, 8))];

  @override
  AppColors copyWith({
    Color? success,
    Color? warning,
    Color? muted,
    Color? border,
    Color? codeBackground,
    Color? sidebar,
    Color? tint,
    Color? shadow,
  }) => AppColors(
    success: success ?? this.success,
    warning: warning ?? this.warning,
    muted: muted ?? this.muted,
    border: border ?? this.border,
    codeBackground: codeBackground ?? this.codeBackground,
    sidebar: sidebar ?? this.sidebar,
    tint: tint ?? this.tint,
    shadow: shadow ?? this.shadow,
  );

  @override
  AppColors lerp(AppColors? other, double t) {
    if (other == null) return this;
    return AppColors(
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      border: Color.lerp(border, other.border, t)!,
      codeBackground: Color.lerp(codeBackground, other.codeBackground, t)!,
      sidebar: Color.lerp(sidebar, other.sidebar, t)!,
      tint: Color.lerp(tint, other.tint, t)!,
      shadow: Color.lerp(shadow, other.shadow, t)!,
    );
  }
}

/// App theme: orange on warm cream (light) and on warm charcoal (dark).
abstract final class AppTheme {
  static ThemeData light() => _build(
    brightness: Brightness.light,
    accent: Brand.orangeDeep,
    onAccent: Colors.white,
    accentContainer: Brand.orangeSoft,
    onAccentContainer: Brand.ember,
    background: const Color(0xFFFFF9F4),
    surface: Colors.white,
    surfaceHigh: const Color(0xFFFFF1E6),
    text: const Color(0xFF1C1917),
    colors: const AppColors(
      success: Color(0xFF16A34A),
      warning: Color(0xFFD97706),
      muted: Color(0xFF78716C),
      border: Color(0xFFF2E4D8),
      codeBackground: Color(0xFFFFF6EE),
      sidebar: Colors.white,
      tint: Color(0xFFFFF4EB),
      shadow: Color(0x14C2410C),
    ),
  );

  static ThemeData dark() => _build(
    brightness: Brightness.dark,
    accent: const Color(0xFFFB923C),
    onAccent: const Color(0xFF1C1206),
    accentContainer: const Color(0xFF4A1D0A),
    onAccentContainer: const Color(0xFFFED7AA),
    background: const Color(0xFF140E0A),
    surface: const Color(0xFF1F1712),
    surfaceHigh: const Color(0xFF2B1F17),
    text: const Color(0xFFFAF5F0),
    colors: const AppColors(
      success: Color(0xFF4ADE80),
      warning: Color(0xFFFBBF24),
      muted: Color(0xFFB4A79B),
      border: Color(0xFF3A2C22),
      codeBackground: Color(0xFF18110C),
      sidebar: Color(0xFF1A130E),
      tint: Color(0xFF2A1A10),
      shadow: Color(0x66000000),
    ),
  );

  static ThemeData _build({
    required Brightness brightness,
    required Color accent,
    required Color onAccent,
    required Color accentContainer,
    required Color onAccentContainer,
    required Color background,
    required Color surface,
    required Color surfaceHigh,
    required Color text,
    required AppColors colors,
  }) {
    final scheme = ColorScheme.fromSeed(seedColor: Brand.orange, brightness: brightness).copyWith(
      primary: accent,
      onPrimary: onAccent,
      primaryContainer: accentContainer,
      onPrimaryContainer: onAccentContainer,
      secondary: Brand.amber,
      onSecondary: const Color(0xFF1C1206),
      secondaryContainer: accentContainer,
      onSecondaryContainer: onAccentContainer,
      tertiary: const Color(0xFFDC2626),
      surface: surface,
      onSurface: text,
      onSurfaceVariant: colors.muted,
      surfaceContainerLowest: background,
      surfaceContainerLow: background,
      surfaceContainer: surfaceHigh,
      surfaceContainerHigh: surfaceHigh,
      surfaceContainerHighest: surfaceHigh,
      outline: colors.muted,
      outlineVariant: colors.border,
      inversePrimary: Brand.orangeSoft,
      surfaceTint: Colors.transparent,
    );
    final borderSide = BorderSide(color: colors.border);
    final base = ThemeData(useMaterial3: true, brightness: brightness, colorScheme: scheme);
    final textTheme = GoogleFonts.plusJakartaSansTextTheme(base.textTheme)
        .copyWith(
          headlineLarge: GoogleFonts.plusJakartaSans(textStyle: base.textTheme.headlineLarge, fontWeight: FontWeight.w800, letterSpacing: -0.8),
          headlineMedium: GoogleFonts.plusJakartaSans(textStyle: base.textTheme.headlineMedium, fontWeight: FontWeight.w800, letterSpacing: -0.6),
          headlineSmall: GoogleFonts.plusJakartaSans(textStyle: base.textTheme.headlineSmall, fontWeight: FontWeight.w700, letterSpacing: -0.4),
          titleLarge: GoogleFonts.plusJakartaSans(textStyle: base.textTheme.titleLarge, fontWeight: FontWeight.w700, letterSpacing: -0.2),
          titleMedium: GoogleFonts.plusJakartaSans(textStyle: base.textTheme.titleMedium, fontWeight: FontWeight.w700),
          titleSmall: GoogleFonts.plusJakartaSans(textStyle: base.textTheme.titleSmall, fontWeight: FontWeight.w700),
          labelLarge: GoogleFonts.plusJakartaSans(textStyle: base.textTheme.labelLarge, fontWeight: FontWeight.w600),
        )
        .apply(bodyColor: text, displayColor: text);

    final buttonText = GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700, fontSize: 15);

    return base.copyWith(
      scaffoldBackgroundColor: background,
      extensions: [colors],
      textTheme: textTheme,
      primaryTextTheme: GoogleFonts.plusJakartaSansTextTheme(base.primaryTextTheme),
      dividerTheme: DividerThemeData(color: colors.border, space: 1, thickness: 1),
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: text,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w800, fontSize: 19, color: text),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        surfaceTintColor: Colors.transparent,
        shadowColor: colors.shadow,
        shape: RoundedRectangleBorder(borderRadius: Radii.large, side: borderSide),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: brightness == Brightness.light ? const Color(0xFFFFFBF7) : surfaceHigh,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        hintStyle: TextStyle(color: colors.muted),
        prefixIconColor: colors.muted,
        border: OutlineInputBorder(borderRadius: Radii.medium, borderSide: borderSide),
        enabledBorder: OutlineInputBorder(borderRadius: Radii.medium, borderSide: borderSide),
        focusedBorder: OutlineInputBorder(borderRadius: Radii.medium, borderSide: BorderSide(color: accent, width: 1.8)),
        errorBorder: OutlineInputBorder(borderRadius: Radii.medium, borderSide: BorderSide(color: scheme.error)),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: Radii.medium,
          borderSide: BorderSide(color: scheme.error, width: 1.8),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 50),
          padding: const EdgeInsets.symmetric(horizontal: 22),
          backgroundColor: accent,
          foregroundColor: onAccent,
          shape: RoundedRectangleBorder(borderRadius: Radii.medium),
          textStyle: buttonText,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          minimumSize: const Size(0, 50),
          padding: const EdgeInsets.symmetric(horizontal: 22),
          backgroundColor: accent,
          foregroundColor: onAccent,
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: Radii.medium),
          textStyle: buttonText,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 50),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          foregroundColor: brightness == Brightness.light ? Brand.orangeDark : accent,
          side: BorderSide(color: accent.withValues(alpha: 0.45), width: 1.4),
          shape: RoundedRectangleBorder(borderRadius: Radii.medium),
          textStyle: buttonText,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: brightness == Brightness.light ? Brand.orangeDark : accent,
          shape: RoundedRectangleBorder(borderRadius: Radii.small),
          textStyle: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(foregroundColor: text)),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: accent,
        foregroundColor: onAccent,
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: Radii.large),
      ),
      chipTheme: base.chipTheme.copyWith(
        side: borderSide,
        backgroundColor: surface,
        selectedColor: accentContainer,
        checkmarkColor: brightness == Brightness.light ? Brand.orangeDark : accent,
        labelStyle: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w600, color: text, fontSize: 13),
        shape: RoundedRectangleBorder(borderRadius: Radii.pill),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : null),
        trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? accent : null),
        trackOutlineColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? accent : colors.border),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? accent : null),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? accent : colors.muted),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: accent,
        linearTrackColor: accentContainer,
        circularTrackColor: Colors.transparent,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          selectedBackgroundColor: accentContainer,
          selectedForegroundColor: onAccentContainer,
          side: borderSide,
          shape: RoundedRectangleBorder(borderRadius: Radii.medium),
        ),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: brightness == Brightness.light ? Brand.orangeDark : accent,
        unselectedLabelColor: colors.muted,
        indicatorColor: accent,
        labelStyle: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700),
        dividerColor: colors.border,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: colors.muted,
        shape: RoundedRectangleBorder(borderRadius: Radii.medium),
        titleTextStyle: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w600, fontSize: 15, color: text),
      ),
      expansionTileTheme: ExpansionTileThemeData(
        iconColor: accent,
        collapsedIconColor: colors.muted,
        shape: const RoundedRectangleBorder(side: BorderSide.none),
        collapsedShape: const RoundedRectangleBorder(side: BorderSide.none),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: Radii.xlarge),
        titleTextStyle: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w800, fontSize: 20, color: text),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        dragHandleColor: colors.border,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.xl))),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        shadowColor: colors.shadow,
        shape: RoundedRectangleBorder(borderRadius: Radii.medium, side: borderSide),
        textStyle: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w600, color: text),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFF292017),
        contentTextStyle: GoogleFonts.plusJakartaSans(color: Colors.white, fontWeight: FontWeight.w600),
        actionTextColor: Brand.orange,
        shape: RoundedRectangleBorder(borderRadius: Radii.medium),
        width: 440,
      ),
      badgeTheme: BadgeThemeData(backgroundColor: Brand.orangeDeep, textColor: Colors.white),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: accentContainer,
        height: 64,
      ),
      navigationRailTheme: NavigationRailThemeData(backgroundColor: colors.sidebar, indicatorColor: accentContainer),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 400),
        decoration: BoxDecoration(color: const Color(0xFF292017), borderRadius: Radii.small),
        textStyle: GoogleFonts.plusJakartaSans(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: accent,
        selectionColor: accent.withValues(alpha: 0.25),
        selectionHandleColor: accent,
      ),
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {for (final platform in TargetPlatform.values) platform: const FadeForwardsPageTransitionsBuilder()},
      ),
    );
  }
}
