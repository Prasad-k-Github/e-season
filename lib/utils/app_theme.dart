import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// One palette for the whole app: deep violet, gold, and soft lilac-grey surfaces.
class AppColors {
  AppColors._();
  static const deepViolet = Color(0xFF1A0533);
  static const midViolet = Color(0xFF2D1B69);
  static const amethyst = Color(0xFF9B59B6);
  static const gold = Color(0xFFE8A020);
  static const lightGold = Color(0xFFF5C563);
  static const bg = Color(0xFFF5F3F9);
  static const muted = Color(0xFF8A94A6);
  static const border = Color(0xFFDDE3EF);
  static const green = Color(0xFF1DA462);
  static const red = Color(0xFFD64545);

  /// Used for headers, hero cards and the ticket.
  static const heroGradient = LinearGradient(
    colors: [deepViolet, midViolet],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}

/// Soft, layered shadow shared by cards.
List<BoxShadow> get softShadow => [
      BoxShadow(
          color: AppColors.deepViolet.withValues(alpha: 0.08),
          blurRadius: 24,
          offset: const Offset(0, 8)),
      BoxShadow(
          color: AppColors.deepViolet.withValues(alpha: 0.04),
          blurRadius: 4,
          offset: const Offset(0, 1)),
    ];

ThemeData buildAppTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.deepViolet,
    primary: AppColors.deepViolet,
    secondary: AppColors.gold,
    surface: Colors.white,
  );
  final text = GoogleFonts.interTextTheme();
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    textTheme: text,
    scaffoldBackgroundColor: AppColors.bg,
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: AppColors.deepViolet,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: GoogleFonts.inter(
          fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.deepViolet),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        elevation: 0,
        minimumSize: const Size.fromHeight(50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: GoogleFonts.inter(fontWeight: FontWeight.w700, fontSize: 14),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.gold,
        foregroundColor: AppColors.deepViolet,
        minimumSize: const Size.fromHeight(50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: GoogleFonts.inter(fontWeight: FontWeight.w700, fontSize: 14),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.deepViolet,
        minimumSize: const Size.fromHeight(48),
        side: const BorderSide(color: AppColors.border, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 14),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: AppColors.midViolet),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.bg,
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.gold, width: 1.6)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.deepViolet,
      contentTextStyle: GoogleFonts.inter(color: Colors.white, fontSize: 13),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    ),
  );
}
