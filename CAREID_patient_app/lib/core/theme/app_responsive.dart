import 'package:flutter/material.dart';

/// Shared responsive layout & accessibility helpers for CareID Patient App.
///
/// Uses [MediaQuery.sizeOf] and [MediaQuery.textScalerOf] without overriding
/// Android system font scaling.
class AppResponsive {
  AppResponsive._();

  static const double minTapTarget = 44.0;

  static double width(BuildContext context) => MediaQuery.sizeOf(context).width;

  static double height(BuildContext context) => MediaQuery.sizeOf(context).height;

  static bool isCompactPhone(BuildContext context) => width(context) < 360;

  static bool isLargePhone(BuildContext context) => width(context) >= 420;

  static bool isLandscape(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return size.width > size.height;
  }

  static double textScale(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(1.0);

  static bool isLargeText(BuildContext context) => textScale(context) >= 1.3;

  static double horizontalPadding(BuildContext context) {
    final w = width(context);
    if (w < 360) return 14.0;
    if (w >= 440) return 20.0;
    return 16.0;
  }

  static double cardPadding(BuildContext context) {
    return isCompactPhone(context) ? 14.0 : 16.0;
  }

  /// Returns an adaptive grid column count that collapses to 1 column when
  /// both viewport width is narrow and system font scale is very large.
  static int adaptiveColumns(
    BuildContext context, {
    int compact = 2,
    int standard = 2,
    int landscape = 4,
    bool collapseOnLargeText = false,
  }) {
    if (isLandscape(context)) return landscape;
    if (collapseOnLargeText && isCompactPhone(context) && textScale(context) >= 1.5) {
      return 1;
    }
    if (isCompactPhone(context)) return compact;
    return standard;
  }

  /// Minimum height helper for buttons/cards that grow when text scales.
  static BoxConstraints minInteractiveHeight([double minHeight = minTapTarget]) {
    return BoxConstraints(minHeight: minHeight, minWidth: minTapTarget);
  }
}
