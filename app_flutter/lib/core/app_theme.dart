import 'package:flutter/material.dart';

/// Renkler risk seviyeleriyle birebir eşleşir; yaşlı kullanıcılar için
/// yüksek kontrast ve büyük tipografi tercih edildi.
class AppColors {
  static const background = Color(0xFF19171B);
  static const surface = Color(0xFF19171B);
  static const border = Color(0xFF423A45);
  static const ink = Color(0xFFF5F1F4);
  static const muted = Color(0xFFB6AEB8);
  static const terracotta = Color(0xFFD28BA4);
  static const sand = Color(0xFF9C83B1);
  static const safe = Color(0xFFB8A5C8);
  static const info = sand;
  static const caution = sand;
  static const danger = Color(0xFFD28BA4);
  static const critical = Color(0xFF9C83B1);
  static const track = Color(0xFF423A45);
}

ThemeData buildAppTheme({required bool largeText}) {
  final scale = largeText ? 1.18 : 1.0;
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      brightness: Brightness.dark,
      seedColor: AppColors.terracotta,
      primary: AppColors.terracotta,
      secondary: AppColors.sand,
      surface: AppColors.surface,
      onSurface: AppColors.ink,
      outline: AppColors.border,
      error: AppColors.terracotta,
    ),
    scaffoldBackgroundColor: AppColors.background,
  );

  return base.copyWith(
        textTheme: base.textTheme.apply(
      bodyColor: AppColors.ink,
      displayColor: AppColors.ink,
    ),
    appBarTheme: const AppBarTheme(
      centerTitle: true,
      elevation: 0,
      backgroundColor: AppColors.background,
      foregroundColor: AppColors.ink,
      titleTextStyle: TextStyle(
        color: AppColors.ink,
        fontSize: 21,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: Size(double.infinity, 64 * scale),
        textStyle: TextStyle(fontSize: 20 * scale, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: Size(double.infinity, 60 * scale),
        textStyle: TextStyle(fontSize: 18 * scale, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        side: BorderSide.none,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      margin: const EdgeInsets.symmetric(vertical: 8),
    ),
    dividerColor: AppColors.border,
    inputDecorationTheme: InputDecorationTheme(
      filled: false,
      labelStyle: const TextStyle(color: AppColors.muted),
      hintStyle: const TextStyle(color: AppColors.muted),
      border: const UnderlineInputBorder(),
      enabledBorder: const UnderlineInputBorder(
        borderSide: BorderSide(color: AppColors.border),
      ),
      focusedBorder: const UnderlineInputBorder(
        borderSide: BorderSide(color: AppColors.terracotta, width: 2),
      ),
    ),
  );
}
