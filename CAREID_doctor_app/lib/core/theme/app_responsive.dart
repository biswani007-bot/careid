import 'package:flutter/material.dart';

/// Shared responsive layout & spacing helpers for CareID Doctor App.
/// Respects Android system font scaling without global clamping or multipliers.
class AppResponsive {
  AppResponsive._();

  static double width(BuildContext context) => MediaQuery.sizeOf(context).width;

  static double height(BuildContext context) =>
      MediaQuery.sizeOf(context).height;

  static bool isCompact(BuildContext context) => width(context) < 360;

  static bool isStandard(BuildContext context) {
    final w = width(context);
    return w >= 360 && w < 420;
  }

  static bool isLarge(BuildContext context) => width(context) >= 420;

  static bool isLandscape(BuildContext context) =>
      MediaQuery.orientationOf(context) == Orientation.landscape;

  static double horizontalPadding(BuildContext context) {
    final w = width(context);
    if (w < 360) return 16.0;
    if (w >= 420) return 24.0;
    return 20.0;
  }

  static double cardPadding(BuildContext context) =>
      isCompact(context) ? 16.0 : 20.0;

  static double sectionSpacing(BuildContext context) =>
      isCompact(context) ? 20.0 : 24.0;

  static double bottomNavClearance(BuildContext context) {
    final paddingBottom = MediaQuery.paddingOf(context).bottom;
    final viewBottom = MediaQuery.viewPaddingOf(context).bottom;
    final inset = viewBottom > 0 ? viewBottom : paddingBottom;
    return inset + 124.0;
  }

  static double heroFontSize(BuildContext context) {
    final w = width(context);
    if (w < 360) return 24.0;
    if (w >= 420) return 30.0;
    return 28.0;
  }

  static double pageHeadingSize(BuildContext context) =>
      isCompact(context) ? 22.0 : 24.0;

  static double sectionHeadingSize(BuildContext context) =>
      isCompact(context) ? 18.0 : 20.0;

  static double cardTitleSize(BuildContext context) =>
      isCompact(context) ? 16.0 : 17.0;

  static bool isHighTextScale(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(14) >= 20;
}
