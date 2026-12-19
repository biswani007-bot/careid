import 'dart:io';
import 'package:flutter/material.dart';
import '../network/api_constants.dart';
import '../session/session_manager.dart';

/// Reusable avatar image widget that securely handles:
/// 1. Network URLs (http/https) with Authorization bearer token
/// 2. Relative Backend API paths (/api/v1/patients/me/photo/file/...)
/// 3. Flutter asset paths (assets/images/...)
/// 4. Graceful fallback to default patient avatar on failure
class CareIDAvatarImage extends StatelessWidget {
  final String? avatarUrl;
  final double? width;
  final double? height;
  final BoxFit fit;
  final Widget? placeholder;

  const CareIDAvatarImage({
    super.key,
    this.avatarUrl,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.placeholder,
  });

  Widget _defaultFallback() {
    return placeholder ??
        Container(
          width: width,
          height: height,
          color: const Color(0xFFEFF4FF),
          alignment: Alignment.center,
          child: Icon(
            Icons.person_outline_rounded,
            size: (width != null) ? width! * 0.52 : 24,
            color: const Color(0xFF28006D),
          ),
        );
  }

  @override
  Widget build(BuildContext context) {
    final raw = avatarUrl?.trim();
    if (raw == null || raw.isEmpty) {
      return _defaultFallback();
    }

    if (raw.startsWith('http://') || raw.startsWith('https://')) {
      final token = SessionManager.instance.accessToken;
      final headers = (token != null && token.isNotEmpty)
          ? {HttpHeaders.authorizationHeader: 'Bearer $token'}
          : null;
      return Image.network(
        raw,
        key: ValueKey(raw),
        width: width,
        height: height,
        fit: fit,
        headers: headers,
        loadingBuilder: (context, child, loadingProgress) =>
            loadingProgress == null ? child : _defaultFallback(),
        errorBuilder: (context, error, stackTrace) => _defaultFallback(),
      );
    }

    if (raw.startsWith('/')) {
      final baseUrl = ApiConstants.baseUrl;
      final host = baseUrl.contains('/api/v1')
          ? baseUrl.substring(0, baseUrl.indexOf('/api/v1'))
          : baseUrl;
      final fullUrl = '$host$raw';
      final token = SessionManager.instance.accessToken;
      final headers = (token != null && token.isNotEmpty)
          ? {HttpHeaders.authorizationHeader: 'Bearer $token'}
          : null;
      return Image.network(
        fullUrl,
        key: ValueKey(fullUrl),
        width: width,
        height: height,
        fit: fit,
        headers: headers,
        loadingBuilder: (context, child, loadingProgress) =>
            loadingProgress == null ? child : _defaultFallback(),
        errorBuilder: (context, error, stackTrace) => _defaultFallback(),
      );
    }

    // Asset image
    return Image.asset(
      raw,
      width: width,
      height: height,
      fit: fit,
      errorBuilder: (context, error, stackTrace) => _defaultFallback(),
    );
  }
}
