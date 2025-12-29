import 'package:flutter/material.dart';

class AppColors {
  // Primary Brand Colors (updated to orange-based palette)
  static const Color primary = Color(0xFFFF9017); // main orange
  static const Color primaryDark = Color(0xFFEF6C00); // darker orange
  static const Color primaryGradientStart = Color(0xFFFFA726); // gradient start (lighter orange)
  static const Color primaryGradientEnd = Color(0xFFFF8A00); // gradient end

  // Legacy aliases (keeps older code working)
  static const Color primaryBlue = primary;
  static const Color blueText = Color(0xFF0A69CF);
  static const Color yellowText = Color(0xFFFFCC00);
  static const Color iconBlue = primary;

  // Background and surfaces
  static const Color background = Color(0xFFFDF6F1); // warm beige background from mock
  static const Color surface = Color(0xFFFFFFFF); // cards and sheets

  // Text Colors
  static const Color textDark = Color(0xFF2B2B2B);    // Headings
  static const Color textGray = Color(0xFF9A9A9A);    // Subtitles, hints
  static const Color textLight = Colors.white;

  // Status/Functional Colors
  static const Color success = Color(0xFF2ECC71);     // green success
  static const Color warning = Color(0xFFFFC107);     // yellow warning
  static const Color error = Color(0xFFD32F2F);       // error/destructive

  // Legacy status names
  static const Color green = success;
  static const Color orange = warning;

  // Input and border
  static const Color inputBg = Color(0xFFF9F5F3);     // text field background (very light warm)
  static const Color border = Color(0xFFFFA726);      // used for thin borders and outlines

  // Helper for subtle shadows (not a Color constant; example usage: AppColors.shadow)
  static const Color shadow = Color(0x14000000); // black with low opacity
}