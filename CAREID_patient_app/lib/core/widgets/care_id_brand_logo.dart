import 'package:flutter/material.dart';

/// Centralized CareID branding asset references and reusable transparent logo widget.
class CareIdBrandLogo extends StatelessWidget {
  static const String brandLogoAsset =
      'assets/images/careid_brand_logo_transparent.png';
  static const String splashHeroAsset = 'assets/images/careid_splash_hero.jpg';

  final double? width;
  final double? height;
  final bool compact;

  const CareIdBrandLogo({
    super.key,
    this.width,
    this.height,
    this.compact = false,
  });

  const CareIdBrandLogo.compact({
    super.key,
    this.height = 34,
    this.width,
  }) : compact = true;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      brandLogoAsset,
      width: width,
      height: compact ? (height ?? 32) : height,
      fit: BoxFit.contain,
      filterQuality: compact ? FilterQuality.medium : FilterQuality.high,
    );
  }
}
