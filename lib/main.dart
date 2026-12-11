import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'core/theme/app_colors.dart';
import 'data/services/api_service.dart';
import 'logic/auth_provider.dart';
import 'logic/activity_provider.dart';
import 'logic/asn_provider.dart'; // NEW: import AsnProvider
import 'logic/validator_provider.dart';
import 'ui/features/auth/splash_screen.dart';
import 'core/services/notification_service.dart'; // <-- added import

void main() {
  if (kReleaseMode) debugPrint = (String? message, {int? wrapWidth}) {};
  runZoned(() {
    final apiService = ApiService();
    runApp(
    // Wrap entire app in MultiProvider
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider(apiService)),
        ChangeNotifierProvider(create: (_) => ActivityProvider()),
        ChangeNotifierProvider(create: (_) => AsnProvider()), // NEW: provide ASN state
        ChangeNotifierProvider(create: (_) => ValidatorProvider()),
      ],
      child: const ProductivityApp(),
    ),
    );
  }, zoneSpecification: kReleaseMode
      ? ZoneSpecification(print: (self, parent, zone, message) {})
      : null);
}

class ProductivityApp extends StatelessWidget {
  const ProductivityApp({super.key});

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme(
      brightness: Brightness.light,
      primary: AppColors.primary,
      onPrimary: AppColors.textLight,
      secondary: AppColors.primaryGradientStart,
      onSecondary: AppColors.textLight,
      error: AppColors.error,
      onError: AppColors.textLight,
      surface: AppColors.surface,
      onSurface: AppColors.textDark,
    );

    return MaterialApp(
      title: 'Productivity ASN',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: colorScheme,
        scaffoldBackgroundColor: AppColors.background,
        textTheme: GoogleFonts.poppinsTextTheme().apply(
          bodyColor: AppColors.textDark,
          displayColor: AppColors.textDark,
        ),
        appBarTheme: AppBarTheme(
          backgroundColor: AppColors.surface,
          elevation: 0,
          iconTheme: const IconThemeData(color: Colors.black),
          titleTextStyle: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.w600, color: AppColors.textDark),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: AppColors.textLight,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 24),
            elevation: 2,
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.primary,
            side: BorderSide(color: AppColors.border),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: AppColors.inputBg,
          contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: AppColors.border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: AppColors.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: AppColors.primary),
          ),
          labelStyle: TextStyle(color: AppColors.textGray),
          hintStyle: TextStyle(color: AppColors.textGray),
          errorStyle: TextStyle(color: AppColors.error),
        ),
        bottomNavigationBarTheme: BottomNavigationBarThemeData(
          backgroundColor: AppColors.surface,
          selectedItemColor: AppColors.primary,
          unselectedItemColor: AppColors.textGray,
          showUnselectedLabels: true,
        ),
        cardTheme: CardThemeData(
          color: AppColors.surface,
          elevation: 2,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        shadowColor: AppColors.shadow,
      ),
      scaffoldMessengerKey: NotificationService.scaffoldMessengerKey, // <-- attach global messenger key
      home: const SplashScreen(),
    );
  }
}
