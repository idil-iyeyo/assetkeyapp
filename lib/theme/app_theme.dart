// AI-assisted: Antigravity (Gemini Carbon / Neon), see AI Log #1, #9.
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

/// Semantic color token set registered as a [ThemeExtension] so every screen,
/// widget, badge, and [CustomPainter] adapts cleanly between Light and Dark modes
/// while meeting WCAG 2.1 AA contrast ratios (>= 4.5:1 for normal text).
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.appBackground,
    required this.cardSurface,
    required this.subtleSurface,
    required this.hairlineBorder,
    required this.primaryText,
    required this.secondaryText,
    required this.primaryBrandFill,
    required this.onPrimaryBrand,
    required this.primaryBrandText,
    required this.accentOrange,
    required this.accentOrangeFill,
    required this.onAccentOrangeFill,
    required this.accentOrangeText,
    required this.accentSoftFill,
    required this.workingText,
    required this.workingFill,
    required this.needsServiceText,
    required this.needsServiceFill,
    required this.brokenText,
    required this.brokenFill,
    required this.destructiveFill,
    required this.onDestructiveFill,
  });

  final Color appBackground;
  final Color cardSurface;
  final Color subtleSurface;
  final Color hairlineBorder;
  final Color primaryText;
  final Color secondaryText;
  final Color primaryBrandFill;
  final Color onPrimaryBrand;
  final Color primaryBrandText;
  final Color accentOrange;
  final Color accentOrangeFill;
  final Color onAccentOrangeFill;
  final Color accentOrangeText;
  final Color accentSoftFill;
  final Color workingText;
  final Color workingFill;
  final Color needsServiceText;
  final Color needsServiceFill;
  final Color brokenText;
  final Color brokenFill;
  final Color destructiveFill;
  final Color onDestructiveFill;

  /// Soft, desaturated 60-30-10 light palette on a pure white canvas.
  static const AppPalette light = AppPalette(
    appBackground: Color(0xFFFFFFFF),
    cardSurface: Color(0xFFFFFFFF),
    subtleSurface: Color(0xFFF7F8FA),
    hairlineBorder: Color(0xFFE5E7EB),
    primaryText: Color(0xFF1F2937),
    // Darkened slightly from #6B7280 so contrast on #F7F8FA subtleSurface is 5.39:1.
    secondaryText: Color(0xFF5B6472),
    primaryBrandFill: Color(0xFF2F4858),
    onPrimaryBrand: Color(0xFFFFFFFF),
    primaryBrandText: Color(0xFF2F4858),
    accentOrange: Color(0xFFC2724F),
    accentOrangeFill: Color(0xFFB05C38),
    onAccentOrangeFill: Color(0xFFFFFFFF),
    accentOrangeText: Color(0xFF9E4F2E),
    accentSoftFill: Color(0xFFFAF1EC),
    workingText: Color(0xFF2E6B4E),
    workingFill: Color(0xFFEDF7F1),
    needsServiceText: Color(0xFF8F5B14),
    needsServiceFill: Color(0xFFFDF6E9),
    brokenText: Color(0xFFA63A3A),
    brokenFill: Color(0xFFFDF0F0),
    destructiveFill: Color(0xFFA63A3A),
    onDestructiveFill: Color(0xFFFFFFFF),
  );

  /// Deep Industrial Slate dark palette with lifted slate-teal & terracotta accents.
  static const AppPalette dark = AppPalette(
    appBackground: Color(0xFF0F141A),
    cardSurface: Color(0xFF161E27),
    subtleSurface: Color(0xFF1E2834),
    hairlineBorder: Color(0xFF2D3B4B),
    primaryText: Color(0xFFE8EEF4),
    secondaryText: Color(0xFF98A7B8),
    primaryBrandFill: Color(0xFF38627A),
    onPrimaryBrand: Color(0xFFF8FAFC),
    primaryBrandText: Color(0xFF8EC0D8),
    accentOrange: Color(0xFFDF8B68),
    accentOrangeFill: Color(0xFFB05C38),
    onAccentOrangeFill: Color(0xFFFFFFFF),
    accentOrangeText: Color(0xFFF0A484),
    accentSoftFill: Color(0xFF2B1E19),
    workingText: Color(0xFF68D39A),
    workingFill: Color(0xFF13281E),
    needsServiceText: Color(0xFFF2BC68),
    needsServiceFill: Color(0xFF291F11),
    brokenText: Color(0xFFF68B8B),
    brokenFill: Color(0xFF2C1619),
    destructiveFill: Color(0xFFB53D3D),
    onDestructiveFill: Color(0xFFFFFFFF),
  );

  @override
  AppPalette copyWith({
    Color? appBackground,
    Color? cardSurface,
    Color? subtleSurface,
    Color? hairlineBorder,
    Color? primaryText,
    Color? secondaryText,
    Color? primaryBrandFill,
    Color? onPrimaryBrand,
    Color? primaryBrandText,
    Color? accentOrange,
    Color? accentOrangeFill,
    Color? onAccentOrangeFill,
    Color? accentOrangeText,
    Color? accentSoftFill,
    Color? workingText,
    Color? workingFill,
    Color? needsServiceText,
    Color? needsServiceFill,
    Color? brokenText,
    Color? brokenFill,
    Color? destructiveFill,
    Color? onDestructiveFill,
  }) {
    return AppPalette(
      appBackground: appBackground ?? this.appBackground,
      cardSurface: cardSurface ?? this.cardSurface,
      subtleSurface: subtleSurface ?? this.subtleSurface,
      hairlineBorder: hairlineBorder ?? this.hairlineBorder,
      primaryText: primaryText ?? this.primaryText,
      secondaryText: secondaryText ?? this.secondaryText,
      primaryBrandFill: primaryBrandFill ?? this.primaryBrandFill,
      onPrimaryBrand: onPrimaryBrand ?? this.onPrimaryBrand,
      primaryBrandText: primaryBrandText ?? this.primaryBrandText,
      accentOrange: accentOrange ?? this.accentOrange,
      accentOrangeFill: accentOrangeFill ?? this.accentOrangeFill,
      onAccentOrangeFill: onAccentOrangeFill ?? this.onAccentOrangeFill,
      accentOrangeText: accentOrangeText ?? this.accentOrangeText,
      accentSoftFill: accentSoftFill ?? this.accentSoftFill,
      workingText: workingText ?? this.workingText,
      workingFill: workingFill ?? this.workingFill,
      needsServiceText: needsServiceText ?? this.needsServiceText,
      needsServiceFill: needsServiceFill ?? this.needsServiceFill,
      brokenText: brokenText ?? this.brokenText,
      brokenFill: brokenFill ?? this.brokenFill,
      destructiveFill: destructiveFill ?? this.destructiveFill,
      onDestructiveFill: onDestructiveFill ?? this.onDestructiveFill,
    );
  }

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      appBackground: Color.lerp(appBackground, other.appBackground, t)!,
      cardSurface: Color.lerp(cardSurface, other.cardSurface, t)!,
      subtleSurface: Color.lerp(subtleSurface, other.subtleSurface, t)!,
      hairlineBorder: Color.lerp(hairlineBorder, other.hairlineBorder, t)!,
      primaryText: Color.lerp(primaryText, other.primaryText, t)!,
      secondaryText: Color.lerp(secondaryText, other.secondaryText, t)!,
      primaryBrandFill: Color.lerp(
        primaryBrandFill,
        other.primaryBrandFill,
        t,
      )!,
      onPrimaryBrand: Color.lerp(onPrimaryBrand, other.onPrimaryBrand, t)!,
      primaryBrandText: Color.lerp(
        primaryBrandText,
        other.primaryBrandText,
        t,
      )!,
      accentOrange: Color.lerp(accentOrange, other.accentOrange, t)!,
      accentOrangeFill: Color.lerp(
        accentOrangeFill,
        other.accentOrangeFill,
        t,
      )!,
      onAccentOrangeFill: Color.lerp(
        onAccentOrangeFill,
        other.onAccentOrangeFill,
        t,
      )!,
      accentOrangeText: Color.lerp(
        accentOrangeText,
        other.accentOrangeText,
        t,
      )!,
      accentSoftFill: Color.lerp(accentSoftFill, other.accentSoftFill, t)!,
      workingText: Color.lerp(workingText, other.workingText, t)!,
      workingFill: Color.lerp(workingFill, other.workingFill, t)!,
      needsServiceText: Color.lerp(
        needsServiceText,
        other.needsServiceText,
        t,
      )!,
      needsServiceFill: Color.lerp(
        needsServiceFill,
        other.needsServiceFill,
        t,
      )!,
      brokenText: Color.lerp(brokenText, other.brokenText, t)!,
      brokenFill: Color.lerp(brokenFill, other.brokenFill, t)!,
      destructiveFill: Color.lerp(destructiveFill, other.destructiveFill, t)!,
      onDestructiveFill: Color.lerp(
        onDestructiveFill,
        other.onDestructiveFill,
        t,
      )!,
    );
  }
}

/// Convenience accessors on [BuildContext] for the active [AppPalette] and mode.
extension AppThemeContext on BuildContext {
  AppPalette get palette =>
      Theme.of(this).extension<AppPalette>() ?? AppPalette.light;

  bool get isDarkMode => Theme.of(this).brightness == Brightness.dark;
}

/// Shared minimalist geometry & spacing constants.
abstract final class AppDimensions {
  static const double borderWidth = 1.0;
  static const double focusBorderWidth = 1.5;
  static const double radiusValue = 10.0;
  static const BorderRadius borderRadius = BorderRadius.all(
    Radius.circular(radiusValue),
  );
  static const double minTouchTarget = 52.0;
  static const double minIconTarget = 48.0;
}

/// Typography system pairing IBM Plex Sans (UI/headers) with JetBrains Mono (technical IDs/metrics).
/// Colors default to `null` so widgets automatically inherit from the active [ThemeData].
abstract final class AppTypography {
  static TextStyle heading({
    double fontSize = 20,
    FontWeight fontWeight = FontWeight.w700,
    Color? color,
    double letterSpacing = -0.3,
  }) {
    return GoogleFonts.ibmPlexSans(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
      height: 1.2,
    );
  }

  static TextStyle label({
    double fontSize = 14,
    FontWeight fontWeight = FontWeight.w600,
    Color? color,
    double letterSpacing = 0.0,
  }) {
    return GoogleFonts.ibmPlexSans(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
      height: 1.35,
    );
  }

  static TextStyle sectionHeader({
    Color? color,
  }) {
    return GoogleFonts.ibmPlexSans(
      fontSize: 12,
      fontWeight: FontWeight.w700,
      color: color,
      letterSpacing: 0.8,
      height: 1.2,
    );
  }

  static TextStyle body({
    double fontSize = 14,
    FontWeight fontWeight = FontWeight.w400,
    Color? color,
  }) {
    return GoogleFonts.ibmPlexSans(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: 1.45,
    );
  }

  static TextStyle mono({
    double fontSize = 13,
    FontWeight fontWeight = FontWeight.w600,
    Color? color,
    double letterSpacing = 0.4,
  }) {
    return GoogleFonts.jetBrainsMono(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
      height: 1.25,
    );
  }

  static TextStyle kpiNumeral({
    Color? color,
    double fontSize = 28,
  }) {
    return GoogleFonts.jetBrainsMono(
      fontSize: fontSize,
      fontWeight: FontWeight.w700,
      color: color,
      letterSpacing: -0.5,
      height: 1.1,
    );
  }
}

/// Minimalist fade-only page transition (no slide or zoom).
class _MinimalFadePageTransitionsBuilder extends PageTransitionsBuilder {
  const _MinimalFadePageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    return FadeTransition(opacity: curved, child: child);
  }
}

/// Centralized flat, minimalist Light and Deep Industrial Slate Dark themes.
abstract final class AppTheme {
  static OutlineInputBorder _inputBorder(
    Color color, {
    double width = AppDimensions.borderWidth,
  }) {
    return OutlineInputBorder(
      borderRadius: AppDimensions.borderRadius,
      borderSide: BorderSide(color: color, width: width),
    );
  }

  static ThemeData get lightTheme =>
      _buildTheme(AppPalette.light, Brightness.light);

  static ThemeData get darkTheme =>
      _buildTheme(AppPalette.dark, Brightness.dark);

  static ThemeData _buildTheme(AppPalette p, Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final baseTheme = isDark ? ThemeData.dark() : ThemeData.light();
    final baseTextTheme = GoogleFonts.ibmPlexSansTextTheme(baseTheme.textTheme)
        .apply(
          bodyColor: p.primaryText,
          displayColor: p.primaryText,
        );
    final textTheme = baseTextTheme.copyWith(
      bodyLarge: (baseTextTheme.bodyLarge ?? AppTypography.body(fontSize: 16))
          .copyWith(fontSize: 16, color: p.primaryText),
    );

    final colorScheme = isDark
        ? ColorScheme.dark(
            primary: p.primaryBrandFill,
            onPrimary: p.onPrimaryBrand,
            secondary: p.accentOrange,
            onSecondary: p.onAccentOrangeFill,
            surface: p.cardSurface,
            onSurface: p.primaryText,
            error: p.brokenText,
            onError: p.cardSurface,
            outline: p.hairlineBorder,
          )
        : ColorScheme.light(
            primary: p.primaryBrandFill,
            onPrimary: p.onPrimaryBrand,
            secondary: p.accentOrange,
            onSecondary: p.onAccentOrangeFill,
            surface: p.cardSurface,
            onSurface: p.primaryText,
            error: p.brokenText,
            onError: p.cardSurface,
            outline: p.hairlineBorder,
          );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      extensions: <ThemeExtension<dynamic>>[p],
      scaffoldBackgroundColor: p.appBackground,
      canvasColor: p.appBackground,
      cardColor: p.cardSurface,
      dividerColor: p.hairlineBorder,
      shadowColor: Colors.transparent,
      splashFactory: NoSplash.splashFactory,
      highlightColor: p.primaryBrandText.withValues(alpha: 0.08),
      hoverColor: p.subtleSurface,
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          for (final platform in TargetPlatform.values)
            platform: const _MinimalFadePageTransitionsBuilder(),
        },
      ),
      textTheme: textTheme,
      appBarTheme: AppBarThemeData(
        backgroundColor: p.appBackground,
        foregroundColor: p.primaryText,
        systemOverlayStyle:
            isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        elevation: 0,
        scrolledUnderElevation: 0,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: AppTypography.heading(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: p.primaryText,
          letterSpacing: -0.2,
        ),
        iconTheme: IconThemeData(color: p.primaryText, size: 22),
        shape: Border(
          bottom: BorderSide(
            color: p.hairlineBorder,
            width: AppDimensions.borderWidth,
          ),
        ),
      ),
      cardTheme: CardThemeData(
        color: p.cardSurface,
        elevation: 0,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: AppDimensions.borderRadius,
          side: BorderSide(
            color: p.hairlineBorder,
            width: AppDimensions.borderWidth,
          ),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: p.hairlineBorder,
        thickness: AppDimensions.borderWidth,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: p.subtleSurface,
        isDense: false,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 15,
        ),
        labelStyle: AppTypography.label(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: p.secondaryText,
        ),
        floatingLabelStyle: AppTypography.label(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: p.primaryBrandText,
        ),
        hintStyle: AppTypography.body(
          fontSize: 14,
          color: p.secondaryText,
        ),
        helperStyle: AppTypography.body(
          fontSize: 12,
          color: p.secondaryText,
        ),
        errorStyle: AppTypography.label(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: p.brokenText,
        ),
        prefixIconColor: p.secondaryText,
        suffixIconColor: p.secondaryText,
        border: _inputBorder(p.hairlineBorder),
        enabledBorder: _inputBorder(p.hairlineBorder),
        focusedBorder: _inputBorder(
          p.primaryBrandText,
          width: AppDimensions.focusBorderWidth,
        ),
        errorBorder: _inputBorder(p.brokenText),
        focusedErrorBorder: _inputBorder(
          p.brokenText,
          width: AppDimensions.focusBorderWidth,
        ),
        disabledBorder: _inputBorder(
          p.hairlineBorder.withValues(alpha: 0.7),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: p.primaryBrandFill,
          foregroundColor: p.onPrimaryBrand,
          disabledBackgroundColor: p.hairlineBorder,
          disabledForegroundColor: p.secondaryText,
          elevation: 0,
          shadowColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          minimumSize: const Size(double.infinity, AppDimensions.minTouchTarget),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          shape: const RoundedRectangleBorder(
            borderRadius: AppDimensions.borderRadius,
          ),
          textStyle: AppTypography.label(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.3,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: p.cardSurface,
          foregroundColor: p.primaryText,
          disabledForegroundColor: p.secondaryText,
          elevation: 0,
          shadowColor: Colors.transparent,
          minimumSize: const Size(double.infinity, AppDimensions.minTouchTarget),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          side: BorderSide(
            color: p.hairlineBorder,
            width: AppDimensions.borderWidth,
          ),
          shape: const RoundedRectangleBorder(
            borderRadius: AppDimensions.borderRadius,
          ),
          textStyle: AppTypography.label(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.2,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.primaryBrandText,
          minimumSize: const Size(
            AppDimensions.minIconTarget,
            AppDimensions.minIconTarget,
          ),
          shape: const RoundedRectangleBorder(
            borderRadius: AppDimensions.borderRadius,
          ),
          textStyle: AppTypography.label(
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: p.primaryText,
          minimumSize: const Size(
            AppDimensions.minIconTarget,
            AppDimensions.minIconTarget,
          ),
          shape: const RoundedRectangleBorder(
            borderRadius: AppDimensions.borderRadius,
          ),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: p.primaryBrandFill,
        foregroundColor: p.onPrimaryBrand,
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: AppDimensions.borderRadius,
        ),
        extendedTextStyle: AppTypography.label(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
        ),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: p.cardSurface,
        elevation: 0,
        selectedItemColor: p.primaryBrandText,
        unselectedItemColor: p.secondaryText,
        type: BottomNavigationBarType.fixed,
        selectedLabelStyle: AppTypography.label(
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelStyle: AppTypography.label(
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.cardSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(16),
          ),
          side: BorderSide(
            color: p.hairlineBorder,
            width: AppDimensions.borderWidth,
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.cardSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        titleTextStyle: AppTypography.heading(
          fontSize: 18,
          color: p.primaryText,
        ),
        contentTextStyle: AppTypography.body(
          fontSize: 14,
          color: p.secondaryText,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: AppDimensions.borderRadius,
          side: BorderSide(
            color: p.hairlineBorder,
            width: AppDimensions.borderWidth,
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: p.subtleSurface,
        selectedColor: p.primaryBrandFill,
        elevation: 0,
        pressElevation: 0,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: AppDimensions.borderRadius,
          side: BorderSide(
            color: p.hairlineBorder,
            width: AppDimensions.borderWidth,
          ),
        ),
        labelStyle: AppTypography.label(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: p.primaryText,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: p.primaryBrandFill,
        contentTextStyle: AppTypography.body(
          fontSize: 13,
          color: p.onPrimaryBrand,
        ),
        actionTextColor: p.onPrimaryBrand,
        elevation: 0,
        behavior: SnackBarBehavior.floating,
        shape: const RoundedRectangleBorder(
          borderRadius: AppDimensions.borderRadius,
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: p.primaryBrandText,
        linearTrackColor: p.subtleSurface,
      ),
    );
  }
}

/// Enforces uppercase input for Asset IDs and Staff IDs while preserving cursor position.
class UpperCaseTextFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    return newValue.copyWith(text: newValue.text.toUpperCase());
  }
}
