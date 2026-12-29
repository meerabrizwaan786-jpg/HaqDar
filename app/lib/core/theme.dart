import 'package:flutter/material.dart';

/// Social impact palette: forest green, emerald, soft green, warm white and charcoal.
class AppColors {
  static const Color green = Color(0xFF176B4A);
  static const Color darkGreen = Color(0xFF0F4E36);
  static const Color emerald = Color(0xFF32936B);
  static const Color soft = Color(0xFFE8F4EC);
  static const Color warm = Color(0xFFF8F7F1);
  static const Color line = Color(0xFFE2E4DA);
  static const Color text = Color(0xFF252D29);
  static const Color muted = Color(0xFF5C6761);
  static const Color gold = Color(0xFFF2B84B);
  static const Color amber = Color(0xFF8A5A00);
  static const Color amberSoft = Color(0xFFFBF0D9);
  static const Color red = Color(0xFF9B2C1C);
  static const Color redSoft = Color(0xFFFBE5E1);
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: AppColors.green).copyWith(
    primary: AppColors.green,
    onPrimary: Colors.white,
    secondary: AppColors.emerald,
    surface: Colors.white,
    onSurface: AppColors.text,
    secondaryContainer: AppColors.soft,
    onSecondaryContainer: AppColors.darkGreen,
  );
  return ThemeData(
    useMaterial3: true,
    fontFamily: 'DMSans',
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.warm,
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.warm,
      foregroundColor: AppColors.text,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(fontFamily: 'DMSans', fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.text),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 48),
        textStyle: const TextStyle(fontFamily: 'DMSans', fontSize: 15, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 48),
        backgroundColor: Colors.white,
        textStyle: const TextStyle(fontFamily: 'DMSans', fontSize: 15, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        side: const BorderSide(color: AppColors.green),
      ),
    ),
  );
}
