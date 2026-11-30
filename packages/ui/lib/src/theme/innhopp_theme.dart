import 'package:flutter/material.dart';

/// The colours in docs/design/design-system.md. Widgets use the theme or
/// these names, never hex values of their own.
abstract final class InnhoppColors {
  static const bg = Color(0xFFF3F9F5);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceMuted = Color(0xFFF8FBF9);
  static const border = Color(0xFFDDE7E1);
  static const divider = Color(0xFFEEF3F0);
  static const ink = Color(0xFF16271F);
  static const inkSecondary = Color(0xFF3E4B46);
  static const inkMuted = Color(0xFF56635E);
  static const headerGreen = Color(0xFF4CAE7D);
  static const primary = Color(0xFF2D7D5A);
  static const primaryPressed = Color(0xFF1F5C41);
  static const primarySoft = Color(0xFFE6F3EA);
  static const urgent = Color(0xFFC1410D);
  static const urgentText = Color(0xFFA8370B);
  static const urgentSoft = Color(0xFFFEF0E7);
  static const urgentBorder = Color(0xFFF1C6AA);
  static const neutralSoft = Color(0xFFF1F3F2);
  static const neutralText = Color(0xFF4A5652);
}

/// The Innhopp theme for both apps. The font is the platform's until Figtree
/// is added as an asset (google_fonts is not an approved package).
ThemeData innhoppTheme() {
  const scheme = ColorScheme.light(
    primary: InnhoppColors.primary,
    onPrimary: Colors.white,
    primaryContainer: InnhoppColors.primarySoft,
    onPrimaryContainer: InnhoppColors.primaryPressed,
    secondary: InnhoppColors.ink,
    onSecondary: Colors.white,
    surface: InnhoppColors.surface,
    onSurface: InnhoppColors.ink,
    onSurfaceVariant: InnhoppColors.inkMuted,
    outline: InnhoppColors.border,
    outlineVariant: InnhoppColors.divider,
    error: InnhoppColors.urgentText,
    onError: Colors.white,
    errorContainer: InnhoppColors.urgentSoft,
    onErrorContainer: InnhoppColors.urgentText,
  );

  const text = TextTheme(
    displaySmall: TextStyle(
      fontSize: 28,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.4,
    ),
    titleLarge: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
    titleMedium: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
    bodyLarge: TextStyle(fontSize: 17, fontWeight: FontWeight.w400),
    bodyMedium: TextStyle(fontSize: 15, fontWeight: FontWeight.w400),
    bodySmall: TextStyle(fontSize: 13, fontWeight: FontWeight.w400),
    labelLarge: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
    labelMedium: TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.6,
    ),
  );

  final rounded = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(99),
  );
  OutlineInputBorder field(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: color, width: width),
      );

  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: InnhoppColors.bg,
    textTheme: text.apply(
      bodyColor: InnhoppColors.ink,
      displayColor: InnhoppColors.ink,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: InnhoppColors.headerGreen,
      // Text on the green header is always ink, never white (design system).
      foregroundColor: InnhoppColors.ink,
      elevation: 0,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        // Primary buttons on mobile are 56 high and fill the width.
        minimumSize: const Size.fromHeight(56),
        shape: rounded,
        textStyle: text.labelLarge,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        shape: rounded,
        foregroundColor: InnhoppColors.ink,
        side: const BorderSide(color: InnhoppColors.border),
        textStyle: text.labelLarge,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(44, 44),
        foregroundColor: InnhoppColors.primary,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: InnhoppColors.surface,
      border: field(InnhoppColors.border),
      enabledBorder: field(InnhoppColors.border),
      focusedBorder: field(InnhoppColors.primary, 2),
      errorBorder: field(InnhoppColors.urgentText),
      focusedErrorBorder: field(InnhoppColors.urgentText, 2),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    ),
  );
}
