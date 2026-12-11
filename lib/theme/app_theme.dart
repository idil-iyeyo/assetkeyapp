import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// Strict "Industrial Slate & Calibration Orange" color tokens for AssetKey.
abstract final class AppColors {
  /// Primary Brand: Headers, Primary CTAs, Active Borders (Deep Instrument Slate)
  static const Color primarySlate = Color(0xFF16212E);

  /// Secondary Accent: NFC Scan Triggers, Focus Rings, Active Chips (Calibration Signal Orange)
  static const Color calibrationOrange = Color(0xFFE06D1B);

  /// Accessible WCAG-AA orange fill (4.58:1 contrast with white text) for filled buttons, chips, and badges
  static const Color calibrationOrangeFill = Color(0xFFC45508);

  /// App Background: Low-glare field canvas (Anodized Cool Gray)
  static const Color appBackground = Color(0xFFF4F5F7);

  /// Card / Input Surface: Crisp Lab White
  static const Color cardSurface = Color(0xFFFFFFFF);

  /// Primary Text: Carbon Ink
  static const Color primaryText = Color(0xFF0F172A);

  /// Secondary / Muted Text: Steel Gray
  static const Color secondaryText = Color(0xFF475569);

  /// Hairline Borders & Dividers: Machined Aluminum
  static const Color hairlineBorder = Color(0xFFCBD5E1);

  /// Status — Working (Industrial Emerald)
  static const Color workingText = Color(0xFF15803D);
  static const Color workingFill = Color(0xFFDCFCE7);

  /// Status — Needs Service (Caution Amber)
  static const Color needsServiceText = Color(0xFFB45309);
  static const Color needsServiceFill = Color(0xFFFEF3C7);

  /// Status — Broken (Fault Crimson)
  static const Color brokenText = Color(0xFFB91C1C);
  static const Color brokenFill = Color(0xFFFEE2E2);
}

/// Shared industrial geometry & spacing constants.
abstract final class AppDimensions {
  static const double borderWidth = 1.5;
  static const double focusBorderWidth = 2.0;
  static const double radiusValue = 6.0;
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

/// Centralized flat, border-first industrial ThemeData.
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
      textTheme: baseTextTheme,
      appBarTheme: AppBarThemeData(
        backgroundColor: AppColors.primarySlate,
        foregroundColor: AppColors.cardSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: AppTypography.heading(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: AppColors.cardSurface,
          letterSpacing: -0.2,
        ),
        iconTheme: const IconThemeData(color: AppColors.cardSurface, size: 22),
        shape: const Border(
          bottom: BorderSide(
            color: AppColors.primarySlate,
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
        fillColor: AppColors.cardSurface,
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
          color: AppColors.secondaryText.withValues(alpha: 0.75),
        ),
        errorStyle: AppTypography.label(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: AppColors.brokenText,
        ),
        border: _inputBorder(AppColors.hairlineBorder),
        enabledBorder: _inputBorder(AppColors.hairlineBorder),
        focusedBorder: _inputBorder(
          AppColors.calibrationOrange,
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
          foregroundColor: AppColors.primarySlate,
          elevation: 0,
          shadowColor: Colors.transparent,
          minimumSize: const Size(double.infinity, AppDimensions.minTouchTarget),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          side: const BorderSide(
            color: AppColors.primarySlate,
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
          side: BorderSide(
            color: AppColors.primarySlate,
            width: AppDimensions.borderWidth,
          ),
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
            top: Radius.circular(AppDimensions.radiusValue),
          ),
          side: BorderSide(
            color: AppColors.primarySlate,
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
            color: AppColors.primarySlate,
            width: AppDimensions.borderWidth,
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.cardSurface,
        selectedColor: AppColors.calibrationOrangeFill,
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
