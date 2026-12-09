import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'app_colors.dart';

/// Typography definitions verified from Figma
class AppTypography {
  AppTypography._();

  static TextStyle heroHeading = GoogleFonts.plusJakartaSans(
    fontSize: 36,
    fontWeight: FontWeight.w700,
    height: 48 / 36,
    letterSpacing: -0.8,
    color: AppColors.primary,
  );

  static TextStyle titleLarge = GoogleFonts.plusJakartaSans(
    fontSize: 24,
    fontWeight: FontWeight.w600,
    height: 32 / 24,
    color: AppColors.textDark,
  );

  static TextStyle titleMedium = GoogleFonts.plusJakartaSans(
    fontSize: 18,
    fontWeight: FontWeight.w600,
    height: 24 / 18,
    color: AppColors.textDark,
  );

  static TextStyle bodyMedium = GoogleFonts.plusJakartaSans(
    fontSize: 16,
    fontWeight: FontWeight.w400,
    height: 24 / 16,
    color: AppColors.textSecondary,
  );

  static TextStyle bodySmall = GoogleFonts.plusJakartaSans(
    fontSize: 14,
    fontWeight: FontWeight.w400,
    height: 20 / 14,
    color: AppColors.textSecondary,
  );

  static TextStyle buttonText = GoogleFonts.plusJakartaSans(
    fontSize: 15,
    fontWeight: FontWeight.w600,
    height: 20 / 15,
    letterSpacing: 0.3,
    color: Colors.white,
  );

  static TextStyle badge = GoogleFonts.plusJakartaSans(
    fontSize: 12,
    fontWeight: FontWeight.w600,
    height: 16 / 12,
    letterSpacing: 0.3,
  );

  static TextStyle sectionHeading = GoogleFonts.plusJakartaSans(
    fontSize: 19,
    fontWeight: FontWeight.w700,
    height: 26 / 19,
    color: AppColors.textDark,
  );

  static TextStyle cardTitle = GoogleFonts.plusJakartaSans(
    fontSize: 16,
    fontWeight: FontWeight.w700,
    height: 22 / 16,
    color: AppColors.textDark,
  );

  static TextStyle secondaryInfo = GoogleFonts.plusJakartaSans(
    fontSize: 13,
    fontWeight: FontWeight.w500,
    height: 18 / 13,
    color: AppColors.textSecondary,
  );

  static TextTheme get textTheme => GoogleFonts.plusJakartaSansTextTheme(
        TextTheme(
          displaySmall: heroHeading,
          headlineMedium: titleLarge,
          titleLarge: sectionHeading,
          titleMedium: cardTitle,
          bodyLarge: bodyMedium,
          bodyMedium: bodySmall,
          bodySmall: secondaryInfo,
          labelLarge: buttonText,
          labelMedium: badge,
        ),
      );
}
