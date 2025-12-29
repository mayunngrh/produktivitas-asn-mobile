import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'app_colors.dart';

class AppTextStyles {
  // Headings
  static TextStyle h1 = GoogleFonts.poppins(
    fontSize: 24, fontWeight: FontWeight.bold, color: AppColors.textDark,
  );

  static TextStyle h2 = GoogleFonts.poppins(
    fontSize: 20, fontWeight: FontWeight.w600, color: AppColors.textDark,
  );

  static TextStyle h3 = GoogleFonts.poppins(
    fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.textDark,
  );

  // Body
  static TextStyle bodyRegular = GoogleFonts.poppins(
    fontSize: 14, fontWeight: FontWeight.normal, color: AppColors.textDark,
  );

  static TextStyle bodySmall = GoogleFonts.poppins(
    fontSize: 12, fontWeight: FontWeight.normal, color: AppColors.textGray,
  );

  // Button Text
  static TextStyle buttonText = GoogleFonts.poppins(
    fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white,
  );
}