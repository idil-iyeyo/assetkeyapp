import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// Soft, desaturated 60-30-10 color palette on a pure white canvas (WCAG AA compliant).
abstract final class AppColors {
  /// Primary Brand: Soft Deep Slate-Teal (9.5:1 on white)
  static const Color primarySlate = Color(0xFF2F4858);

  /// Secondary Accent: Soft Muted Terracotta for focus rings, icons, and subtle accents
  static const Color calibrationOrange = Color(0xFFC2724F);

  /// Accessible WCAG-AA soft clay/terracotta fill (4.74:1 contrast with white text)
  static const Color calibrationOrangeFill = Color(0xFFB05C38);

  /// Darker terracotta text token for light tinted badges (5.22:1 on `accentSoftFill`)
  static const Color calibrationOrangeText = Color(0xFF9E4F2E);

  /// Whisper-soft warm tint for subtle NFC emblems and accent badges
  static const Color accentSoftFill = Color(0xFFFAF1EC);

  /// App Background: Pure White
  static const Color appBackground = Color(0xFFFFFFFF);

  /// Card Surface: Crisp White
  static const Color cardSurface = Color(0xFFFFFFFF);

  /// Subtle recessed surface: Soft Cloud Off-White (inputs, KPI tiles, segmented tracks)
  static const Color subtleSurface = Color(0xFFF7F8FA);

  /// Primary Text: Soft Charcoal Ink
  static const Color primaryText = Color(0xFF1F2937);

  /// Secondary / Muted Text: Calm Cool Gray (WCAG AA on white)
  static const Color secondaryText = Color(0xFF6B7280);

  /// Hairline Borders & Dividers: Soft neutral hairline
  static const Color hairlineBorder = Color(0xFFE5E7EB);

  /// Status — Working (Soft Sage Green)
  static const Color workingText = Color(0xFF2E6B4E);
  static const Color workingFill = Color(0xFFEDF7F1);

  /// Status — Needs Service (Soft Honey Ochre)
  static const Color needsServiceText = Color(0xFF8F5B14);
  static const Color needsServiceFill = Color(0xFFFDF6E9);

  /// Status — Broken (Soft Dusty Rose)
  static const Color brokenText = Color(0xFFA63A3A);
  static const Color brokenFill = Color(0xFFFDF0F0);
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
abstract final class AppTypography {
  static TextStyle heading({
    double fontSize = 20,
    FontWeight fontWeight = FontWeight.w700,
    Color color = AppColors.primaryText,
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
    Color color = AppColors.primaryText,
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
    Color color = AppColors.secondaryText,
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
    Color color = AppColors.primaryText,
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
    Color color = AppColors.primaryText,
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
    required Color color,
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

/// Centralized flat, minimalist soft-palette ThemeData on a pure white canvas.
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

  static ThemeData get lightTheme {
    final baseTextTheme = GoogleFonts.ibmPlexSansTextTheme().apply(
      bodyColor: AppColors.primaryText,
      displayColor: AppColors.primaryText,
    );
    final textTheme = baseTextTheme.copyWith(
      bodyLarge: (baseTextTheme.bodyLarge ?? AppTypography.body(fontSize: 16))
          .copyWith(fontSize: 16),
    );

    const colorScheme = ColorScheme.light(
      primary: AppColors.primarySlate,
      onPrimary: AppColors.cardSurface,
      secondary: AppColors.calibrationOrange,
      onSecondary: AppColors.cardSurface,
      surface: AppColors.cardSurface,
      onSurface: AppColors.primaryText,
      error: AppColors.brokenText,
      onError: AppColors.cardSurface,
      outline: AppColors.hairlineBorder,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.appBackground,
      canvasColor: AppColors.appBackground,
      cardColor: AppColors.cardSurface,
      dividerColor: AppColors.hairlineBorder,
      shadowColor: Colors.transparent,
      splashFactory: NoSplash.splashFactory,
      highlightColor: AppColors.primarySlate.withValues(alpha: 0.05),
      hoverColor: AppColors.subtleSurface,
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          for (final platform in TargetPlatform.values)
            platform: const _MinimalFadePageTransitionsBuilder(),
        },
      ),
      textTheme: textTheme,
      appBarTheme: AppBarThemeData(
        backgroundColor: AppColors.appBackground,
        foregroundColor: AppColors.primaryText,
        systemOverlayStyle: SystemUiOverlayStyle.dark,
        elevation: 0,
        scrolledUnderElevation: 0,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: AppTypography.heading(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: AppColors.primaryText,
          letterSpacing: -0.2,
        ),
        iconTheme: const IconThemeData(color: AppColors.primaryText, size: 22),
        shape: const Border(
          bottom: BorderSide(
            color: AppColors.hairlineBorder,
            width: AppDimensions.borderWidth,
          ),
        ),
      ),
      cardTheme: const CardThemeData(
        color: AppColors.cardSurface,
        elevation: 0,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: AppDimensions.borderRadius,
          side: BorderSide(
            color: AppColors.hairlineBorder,
            width: AppDimensions.borderWidth,
          ),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.hairlineBorder,
        thickness: AppDimensions.borderWidth,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: AppColors.subtleSurface,
        isDense: false,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
        labelStyle: AppTypography.label(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: AppColors.secondaryText,
        ),
        floatingLabelStyle: AppTypography.label(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: AppColors.primarySlate,
        ),
        hintStyle: AppTypography.body(
          fontSize: 14,
          color: AppColors.secondaryText,
        ),
        errorStyle: AppTypography.label(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: AppColors.brokenText,
        ),
        border: _inputBorder(AppColors.hairlineBorder),
        enabledBorder: _inputBorder(AppColors.hairlineBorder),
        focusedBorder: _inputBorder(
          AppColors.primarySlate,
          width: AppDimensions.focusBorderWidth,
        ),
        errorBorder: _inputBorder(AppColors.brokenText),
        focusedErrorBorder: _inputBorder(
          AppColors.brokenText,
          width: AppDimensions.focusBorderWidth,
        ),
        disabledBorder: _inputBorder(
          AppColors.hairlineBorder.withValues(alpha: 0.7),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primarySlate,
          foregroundColor: AppColors.cardSurface,
          disabledBackgroundColor: AppColors.hairlineBorder,
          disabledForegroundColor: AppColors.secondaryText,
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
          backgroundColor: AppColors.cardSurface,
          foregroundColor: AppColors.primaryText,
          elevation: 0,
          shadowColor: Colors.transparent,
          minimumSize: const Size(double.infinity, AppDimensions.minTouchTarget),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          side: const BorderSide(
            color: AppColors.hairlineBorder,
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
          foregroundColor: AppColors.primarySlate,
          minimumSize: const Size(48, 48),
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
        backgroundColor: AppColors.primarySlate,
        foregroundColor: AppColors.cardSurface,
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
          color: AppColors.cardSurface,
          letterSpacing: 0.3,
        ),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: AppColors.cardSurface,
        elevation: 0,
        selectedItemColor: AppColors.primarySlate,
        unselectedItemColor: AppColors.secondaryText,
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
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.cardSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(16),
          ),
          side: BorderSide(
            color: AppColors.hairlineBorder,
            width: AppDimensions.borderWidth,
          ),
        ),
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: AppColors.cardSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: AppDimensions.borderRadius,
          side: BorderSide(
            color: AppColors.hairlineBorder,
            width: AppDimensions.borderWidth,
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.subtleSurface,
        selectedColor: AppColors.primarySlate,
        elevation: 0,
        pressElevation: 0,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: AppDimensions.borderRadius,
          side: BorderSide(
            color: AppColors.hairlineBorder,
            width: AppDimensions.borderWidth,
          ),
        ),
        labelStyle: AppTypography.label(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: AppColors.primaryText,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.primarySlate,
        contentTextStyle: AppTypography.body(
          fontSize: 13,
          color: AppColors.cardSurface,
        ),
        elevation: 0,
        behavior: SnackBarBehavior.floating,
        shape: const RoundedRectangleBorder(
          borderRadius: AppDimensions.borderRadius,
        ),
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
