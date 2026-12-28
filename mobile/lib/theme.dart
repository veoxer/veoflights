import 'package:flutter/material.dart';

/// The same colours as the website.
class Palette {
  static const ink = Color(0xFF16181D);
  static const yellow = Color(0xFFFFCB05);
  static const paper = Color(0xFFF4F5F7);
  static const line = Color(0xFFD9DCE2);
  static const muted = Color(0xFF5C6270);
  static const low = Color(0xFF0B6E35);
  static const lowTint = Color(0xFFE3F3E8);
  static const danger = Color(0xFFB3261E);
}

ThemeData buildTheme() {
  const scheme = ColorScheme(
    brightness: Brightness.light,
    primary: Palette.ink,
    onPrimary: Colors.white,
    secondary: Palette.yellow,
    onSecondary: Palette.ink,
    secondaryContainer: Palette.yellow,
    onSecondaryContainer: Palette.ink,
    error: Palette.danger,
    onError: Colors.white,
    surface: Colors.white,
    onSurface: Palette.ink,
    onSurfaceVariant: Palette.muted,
    outline: Palette.line,
    outlineVariant: Palette.line,
  );
  final radius = BorderRadius.circular(8);
  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: color, width: width));

  const label = TextStyle(fontFamily: 'Readex Pro', fontSize: 16, fontWeight: FontWeight.w600);
  return ThemeData(
    colorScheme: scheme,
    fontFamily: 'Readex Pro',
    scaffoldBackgroundColor: Palette.paper,
    dividerColor: Palette.line,
    appBarTheme: const AppBarTheme(
      backgroundColor: Palette.ink,
      foregroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Palette.yellow,
        foregroundColor: Palette.ink,
        minimumSize: const Size(64, 52),
        textStyle: label,
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Palette.ink,
        minimumSize: const Size(64, 48),
        textStyle: label,
        side: const BorderSide(color: Palette.ink),
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        selectedBackgroundColor: Palette.ink,
        selectedForegroundColor: Colors.white,
        foregroundColor: Palette.muted,
        side: const BorderSide(color: Palette.line),
        minimumSize: const Size(0, 46),
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      enabledBorder: border(Palette.line),
      focusedBorder: border(Palette.ink, 2),
      errorBorder: border(Palette.danger),
      focusedErrorBorder: border(Palette.danger, 2),
    ),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      indicatorColor: Palette.yellow,
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: Palette.ink),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
    ),
  );
}
