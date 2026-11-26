import 'package:flutter/material.dart';

class AppTheme {
  // Brand Colors (Vietnamese warm traditional palette)
  static const Color primaryGreen = Color(0xFF1B5E20);
  static const Color primaryAmber = Color(0xFFB78103);
  static const Color warmIvoryBg = Color(0xFFFAF8F5);
  static const Color surfaceCard = Color(0xFFFFFFFF);

  // Standard Material 3 Theme
  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: primaryGreen,
        background: warmIvoryBg,
        surface: surfaceCard,
        brightness: Brightness.light,
      ),
      scaffoldBackgroundColor: warmIvoryBg,
      appBarTheme: const AppBarTheme(
        backgroundColor: warmIvoryBg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: Color(0xFF1F2937),
          fontSize: 20,
          fontWeight: FontWeight.bold,
        ),
      ),
      cardTheme: CardTheme(
        color: surfaceCard,
        elevation: 0.5,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFFE5E7EB), width: 1),
        ),
      ),
    );
  }

  // Senior Mode Theme (High contrast, minimum 48dp touch targets, 18-20px typography)
  static ThemeData get seniorTheme {
    return ThemeData(
      useMaterial3: true,
      colorScheme: const ColorScheme.light(
        primary: Color(0xFF0F3D12),
        secondary: Color(0xFF8C5C00),
        background: Color(0xFFFFFDF9),
        surface: Colors.white,
        onSurface: Color(0xFF111827),
      ),
      scaffoldBackgroundColor: const Color(0xFFFFFDF9),
      textTheme: const TextTheme(
        bodyLarge: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: Color(0xFF111827)),
        bodyMedium: TextStyle(fontSize: 18, fontWeight: FontWeight.w500, color: Color(0xFF1F2937)),
        titleLarge: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF111827)),
      ),
      cardTheme: CardTheme(
        color: Colors.white,
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: Color(0xFFD1D5DB), width: 1.5),
        ),
      ),
    );
  }
}
