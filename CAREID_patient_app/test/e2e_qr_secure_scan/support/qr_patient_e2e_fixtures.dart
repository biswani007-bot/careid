import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../e2e/helpers/e2e_app_harness.dart';
import '../../e2e/helpers/synthetic_data.dart';

/// Production, seeded-account, and isolated synthetic fixture environment guards.
///
/// Matches `TEST_INFRA.md` & `SCOPE.md` safety rules:
/// - Blocks production domains (`360api.vnvision.in`, `.vnvision.in`, `.careid.in`, `prod.`)
///   and Postgres port `5432`.
/// - Protects seeded integration accounts (`+16505550003`, `+16505550004`) from mutation.
/// - Enforces isolated `+16505559xxx` synthetic phone fixtures.
class QrPatientEnvGuard {
  QrPatientEnvGuard._();

  static const List<String> protectedSeededPhones = <String>[
    '+16505550003',
    '+16505550004',
  ];

  static const List<String> blockedProductionUrlSubstrings = <String>[
    '360api.vnvision.in',
    'qr.vnvision.in',
    '.vnvision.in',
    '.careid.in',
    'prod.',
  ];

  static final RegExp isolatedSyntheticPhonePattern =
      RegExp(r'^\+16505559\d{3}$');

  static void assertSafeUri(Uri uri) {
    final lower = uri.toString().toLowerCase();
    for (final blocked in blockedProductionUrlSubstrings) {
      if (lower.contains(blocked)) {
        throw StateError(
          'QrPatientEnvGuard blocked production URL target "$uri" (matched "$blocked")',
        );
      }
    }
    if (uri.hasPort && uri.port == 5432) {
      throw StateError(
        'QrPatientEnvGuard blocked direct Postgres port 5432 target "$uri"',
      );
    }
    final isAllowedLocal = uri.scheme == 'http' &&
        (uri.host == '127.0.0.1' || uri.host == 'localhost') &&
        uri.port == 3001;
    if (!isAllowedLocal) {
      throw StateError(
        'QrPatientEnvGuard rejected non-local integration target "$uri" '
        '(only http://127.0.0.1:3001 or http://localhost:3001 allowed)',
      );
    }
  }

  static void assertSafeBaseUrl(String rawUrl) {
    final normalized = rawUrl.trim();
    final uri = Uri.tryParse(normalized);
    if (uri == null) {
      throw StateError('QrPatientEnvGuard invalid API base URL: "$rawUrl"');
    }
    assertSafeUri(uri);
    final path = uri.path.endsWith('/')
        ? uri.path.substring(0, uri.path.length - 1)
        : uri.path;
    if (!path.endsWith('/api/v1')) {
      throw StateError(
        'QrPatientEnvGuard expected /api/v1 base path on "$rawUrl"',
      );
    }
  }

  static void assertNotSeededAccount(String phone) {
    final trimmed = phone.trim();
    if (protectedSeededPhones.contains(trimmed)) {
      throw StateError(
        'QrPatientEnvGuard blocked mutation/session seeding on protected seeded account "$trimmed"',
      );
    }
  }

  static void assertIsolatedSyntheticPhone(String phone) {
    final trimmed = phone.trim();
    assertNotSeededAccount(trimmed);
    if (!isolatedSyntheticPhonePattern.hasMatch(trimmed)) {
      throw StateError(
        'QrPatientEnvGuard requires isolated +16505559xxx synthetic phone, got "$trimmed"',
      );
    }
  }
}

/// Canonical opaque-box fixtures and contract validators for Patient App QR E2E tests.
///
/// Derived strictly from `PROJECT.md § Interface Contracts` and `ORIGINAL_REQUEST.md`:
/// - Canonical QR payload: `CAREID-QR-V1:<opaque-token>` where `<opaque-token>`
///   matches `^[A-Za-z0-9_-]{16,128}$` (43-char base64url from 32 random bytes).
/// - Zero PII, raw DB patient UUIDs, or public website URLs in canonical QR payloads.
/// - Zero forbidden prototype/demo strings in any fixture or rendered UI.
class QrPatientE2eFixtures {
  QrPatientE2eFixtures._();

  static const String canonicalPrefix = 'CAREID-QR-V1:';
  static final RegExp canonicalPayloadPattern =
      RegExp(r'^CAREID-QR-V1:[A-Za-z0-9_-]{16,128}$');
  static final RegExp opaqueTokenPattern = RegExp(r'^[A-Za-z0-9_-]{16,128}$');

  // Distinct, cryptographically shaped 43-char base64url opaque tokens (no PII).
  static const String patientACanonicalToken =
      'pA_7kM9xR2vQ8nL4wZ6tB1yH5cJ0fD3sG8mK2qN7vX1';
  static const String patientACanonicalPayload =
      '$canonicalPrefix$patientACanonicalToken';

  static const String patientARotatedToken =
      'pA_rot9Z4mW2xV7cN1qL8kP5jH3gF6dS0aY4uE2iO8rT';
  static const String patientARotatedPayload =
      '$canonicalPrefix$patientARotatedToken';

  static const String patientARenewedToken =
      'pA_ren3B6vC9xZ1nM4kL7jH2gF5dS8aP0qW4eR7tY2uI';
  static const String patientARenewedPayload =
      '$canonicalPrefix$patientARenewedToken';

  static const String patientBCanonicalToken =
      'pB_4nQ8wE2rT6yU1iO9pA5sD3fG7hJ0kL2zX8cV4bN6mQ';
  static const String patientBCanonicalPayload =
      '$canonicalPrefix$patientBCanonicalToken';

  static const String patientBRotatedToken =
      'pB_rot7M3nB6vC1xZ9lK4jH8gF2dS5aP0qW7eR3tY6uI';
  static const String patientBRotatedPayload =
      '$canonicalPrefix$patientBRotatedToken';

  static const String patientACareIdNumber = 'CID-AAAAAAAA';
  static const String patientBCareIdNumber = 'CID-BBBBBBBB';

  static const String patientAHealthCardNumber = 'HC-SYNTH-A001';
  static const String patientBHealthCardNumber = 'HC-SYNTH-B002';

  static const String sharingDisabledCode = 'QR_SHARING_DISABLED';
  static const String sharingDisabledMessage =
      'Public QR sharing is disabled. Enable QR sharing preferences before generating a QR code.';

  static Map<String, dynamic> sharingDisabledErrorBody({
    bool wrappedInData = false,
  }) {
    final payload = <String, dynamic>{
      'code': sharingDisabledCode,
      'message': sharingDisabledMessage,
    };
    if (wrappedInData) {
      return <String, dynamic>{
        'success': false,
        'statusCode': 409,
        'message': sharingDisabledMessage,
        'data': payload,
      };
    }
    return <String, dynamic>{
      'success': false,
      'statusCode': 409,
      'code': sharingDisabledCode,
      'message': sharingDisabledMessage,
    };
  }

  /// Static placeholder SVG asset paths that must NOT appear on active digital
  /// health card or QR preview surfaces once M2 replaces them with live QR codes.
  static const List<String> forbiddenStaticQrPlaceholderSvgAssets = <String>[
    'assets/icons/home_qr_code.svg',
    'assets/icons/qr_preview_matrix.svg',
  ];

  /// Extended forbidden prototype / demo strings (combines M1/M2/M3 forbidden sets).
  static const List<String> forbiddenDemoStrings = <String>[
    ...SyntheticData.forbiddenDemoStrings,
    'Marcus Doe',
    'Eleanor Vance',
    'Eleanor Thompson',
    'Dr. Marcus Thorne',
    'HV-90210-X',
  ];

  static List<String> findForbiddenDemoStrings(String text) {
    final lower = text.toLowerCase();
    return forbiddenDemoStrings
        .where((forbidden) => lower.contains(forbidden.toLowerCase()))
        .toList();
  }

  static bool isCanonicalCareIdQrPayload(String? value) {
    if (value == null) return false;
    return canonicalPayloadPattern.hasMatch(value.trim());
  }

  static String? extractOpaqueToken(String? canonicalPayload) {
    if (canonicalPayload == null) return null;
    final trimmed = canonicalPayload.trim();
    if (!canonicalPayloadPattern.hasMatch(trimmed)) return null;
    return trimmed.substring(canonicalPrefix.length);
  }

  /// Validates that [payload] conforms strictly to `CAREID-QR-V1:<opaque-token>`
  /// and contains zero public URLs, PII, phone numbers, emails, CareID numbers,
  /// or raw database patient UUIDs.
  static void assertCanonicalZeroPiiPayload(
    String? payload, {
    String? patientName,
    String? phone,
    String? email,
    String? careIdNumber,
    String? patientId,
    String? userId,
  }) {
    expect(payload, isNotNull, reason: 'QR payload must not be null');
    final trimmed = payload!.trim();
    expect(
      canonicalPayloadPattern.hasMatch(trimmed),
      isTrue,
      reason: 'Payload "$trimmed" must match CAREID-QR-V1:<opaque-token>',
    );

    final lower = trimmed.toLowerCase();
    expect(lower.contains('http://'), isFalse);
    expect(lower.contains('https://'), isFalse);
    expect(lower.contains('careid://'), isFalse);
    expect(lower.contains('vnvision.in'), isFalse);
    expect(lower.contains('localhost'), isFalse);
    expect(lower.contains('/q/'), isFalse);
    expect(lower.contains('{'), isFalse);

    final sensitiveLiterals = <String?>[
      patientName,
      phone,
      email,
      careIdNumber,
      patientId,
      userId,
      FakeCareIdBackend.patientAProfileId,
      FakeCareIdBackend.patientBProfileId,
      FakeCareIdBackend.patientAUserId,
      FakeCareIdBackend.patientBUserId,
      SyntheticData.patientA.firstName,
      SyntheticData.patientA.lastName,
      SyntheticData.patientA.phone,
      SyntheticData.patientA.email,
      SyntheticData.patientB.firstName,
      SyntheticData.patientB.lastName,
      SyntheticData.patientB.phone,
      SyntheticData.patientB.email,
    ];

    for (final literal in sensitiveLiterals) {
      if (literal == null || literal.trim().isEmpty) continue;
      expect(
        lower.contains(literal.trim().toLowerCase()),
        isFalse,
        reason: 'Canonical QR payload must not leak PII/ID "$literal"',
      );
    }
  }

  /// Builds a canonical `GET /qr/me` response data object.
  static Map<String, dynamic> buildQrMeDataMap({
    required String id,
    required String status,
    required String? qrPayload,
    String? qrUrl,
    required bool qrSharingEnabled,
    required String patientName,
    required String careIdNumber,
    DateTime? issuedAt,
    DateTime? expiresAt,
    DateTime? revokedAt,
    bool? regenerated,
    bool? replaced,
  }) {
    final token = extractOpaqueToken(qrPayload);
    final tokenPreview = token == null
        ? null
        : '${token.substring(0, 6)}...${token.substring(token.length - 4)}';
    return <String, dynamic>{
      'id': id,
      'status': status,
      'environment': 'LOCAL',
      'qrPayload': qrPayload,
      'qrUrl': qrUrl,
      'qrSharingEnabled': qrSharingEnabled,
      'issuedAt': issuedAt?.toUtc().toIso8601String(),
      'expiresAt': expiresAt?.toUtc().toIso8601String(),
      'revokedAt': revokedAt?.toUtc().toIso8601String(),
      'tokenPreview': tokenPreview,
      'patientName': patientName,
      'careIdNumber': careIdNumber,
      'regenerated': ?regenerated,
      'replaced': ?replaced,
    };
  }

  /// Extracts `SvgAssetLoader.assetName` values for every [SvgPicture] in the
  /// current widget tree without relying on private widget internals.
  static List<String> collectRenderedSvgAssetNames(WidgetTester tester) {
    final assets = <String>[];
    for (final element in find.byType(SvgPicture).evaluate()) {
      final svg = element.widget as SvgPicture;
      final loader = svg.bytesLoader;
      if (loader is SvgAssetLoader) {
        assets.add(loader.assetName);
      }
    }
    return assets;
  }

  /// Finds the [QrPainter] attached to the [CustomPaint] inside [qrWidgetFinder]
  /// (avoiding private `QrImageView._data` access) and renders raw RGBA bytes
  /// for parity comparison against a reference [QrPainter] for [expectedPayload].
  static Future<Uint8List> renderDescendantQrPainterRgba(
    WidgetTester tester,
    Finder qrWidgetFinder, {
    double size = 200,
  }) async {
    expect(qrWidgetFinder, findsOneWidget);
    final customPaintFinder = find.descendant(
      of: qrWidgetFinder,
      matching: find.byWidgetPredicate(
        (widget) => widget is CustomPaint && widget.painter is QrPainter,
      ),
    );
    expect(
      customPaintFinder,
      findsOneWidget,
      reason: 'Expected QrImageView to render a CustomPaint backed by QrPainter',
    );
    final paintWidget = tester.widget<CustomPaint>(customPaintFinder);
    final painter = paintWidget.painter! as QrPainter;
    final byteData = await tester.runAsync(
      () => painter.toImageData(size, format: ui.ImageByteFormat.rawRgba),
    );
    expect(byteData, isNotNull);
    return byteData!.buffer.asUint8List();
  }

  /// Renders expected RGBA bytes for [payload] using identical `QrImageView`
  /// defaults used by `QrDashboardPage` (`QrVersions.auto`, `QrErrorCorrectLevel.M`,
  /// `gapless: true`, square eye/data modules).
  static Future<Uint8List> renderExpectedQrRgba(
    WidgetTester tester,
    String payload, {
    double size = 200,
  }) async {
    final expectedPainter = QrPainter(
      data: payload,
      version: QrVersions.auto,
      errorCorrectionLevel: QrErrorCorrectLevel.M,
      gapless: true,
      eyeStyle: const QrEyeStyle(
        eyeShape: QrEyeShape.square,
        color: Colors.black,
      ),
      dataModuleStyle: const QrDataModuleStyle(
        dataModuleShape: QrDataModuleShape.square,
        color: Colors.black,
      ),
    );
    final byteData = await tester.runAsync(
      () => expectedPainter.toImageData(size, format: ui.ImageByteFormat.rawRgba),
    );
    expect(byteData, isNotNull);
    return byteData!.buffer.asUint8List();
  }
}
