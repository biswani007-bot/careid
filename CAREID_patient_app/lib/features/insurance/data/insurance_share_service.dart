import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../domain/models/insurance_models.dart';

typedef InsuranceDirectoryProvider = Future<Directory> Function();
typedef InsuranceShareParamsHandler = Future<ShareResult> Function(
  ShareParams params,
);

enum InsuranceShareFormat { png, pdf }

class InsuranceShareSelection {
  final bool includeProviderName;
  final bool includePolicyNumber;
  final bool maskPolicyNumber;
  final bool includeInsuranceType;
  final bool includeExpiryDate;
  final bool includeStatus;
  final bool includeGroupNumber;
  final bool includeCoverageDetails;

  const InsuranceShareSelection({
    this.includeProviderName = true,
    this.includePolicyNumber = true,
    this.maskPolicyNumber = true,
    this.includeInsuranceType = true,
    this.includeExpiryDate = true,
    this.includeStatus = true,
    this.includeGroupNumber = false,
    this.includeCoverageDetails = false,
  });

  bool get hasAnyFieldSelected =>
      includeProviderName ||
      includePolicyNumber ||
      includeInsuranceType ||
      includeExpiryDate ||
      includeStatus ||
      includeGroupNumber ||
      includeCoverageDetails;

  InsuranceShareSelection copyWith({
    bool? includeProviderName,
    bool? includePolicyNumber,
    bool? maskPolicyNumber,
    bool? includeInsuranceType,
    bool? includeExpiryDate,
    bool? includeStatus,
    bool? includeGroupNumber,
    bool? includeCoverageDetails,
  }) {
    return InsuranceShareSelection(
      includeProviderName: includeProviderName ?? this.includeProviderName,
      includePolicyNumber: includePolicyNumber ?? this.includePolicyNumber,
      maskPolicyNumber: maskPolicyNumber ?? this.maskPolicyNumber,
      includeInsuranceType: includeInsuranceType ?? this.includeInsuranceType,
      includeExpiryDate: includeExpiryDate ?? this.includeExpiryDate,
      includeStatus: includeStatus ?? this.includeStatus,
      includeGroupNumber: includeGroupNumber ?? this.includeGroupNumber,
      includeCoverageDetails:
          includeCoverageDetails ?? this.includeCoverageDetails,
    );
  }

  /// Builds strictly opt-in disclosed key-value pairs from [policy].
  /// Never exposes tokens, internal IDs, private attachment URLs, or PII.
  List<MapEntry<String, String>> buildDisclosedFields(InsurancePolicy policy) {
    final entries = <MapEntry<String, String>>[];

    if (includeProviderName && policy.providerName.trim().isNotEmpty) {
      entries.add(MapEntry('Provider', policy.providerName.trim()));
    }

    if (includePolicyNumber && policy.policyNumber.trim().isNotEmpty) {
      final value = maskPolicyNumber
          ? InsuranceShareService.maskPolicyNumberValue(policy.policyNumber)
          : policy.policyNumber.trim();
      entries.add(MapEntry('Policy Number', value));
    }

    if (includeInsuranceType && policy.insuranceType.trim().isNotEmpty) {
      entries.add(MapEntry('Insurance Type', policy.insuranceType.trim()));
    }

    if (includeExpiryDate && policy.expiryDate.trim().isNotEmpty) {
      entries.add(MapEntry('Valid Up To', policy.expiryDate.trim()));
    }

    if (includeStatus && policy.status.trim().isNotEmpty) {
      entries.add(MapEntry('Status', policy.status.trim()));
    }

    if (includeGroupNumber && policy.groupNumber.trim().isNotEmpty) {
      entries.add(MapEntry('Group Number', policy.groupNumber.trim()));
    }

    final coverage = policy.coverageDetails?.trim() ?? '';
    if (includeCoverageDetails && coverage.isNotEmpty) {
      entries.add(MapEntry('Coverage Details', coverage));
    }

    return entries;
  }
}

class InsuranceShareResult {
  final bool completed;
  final bool cancelled;
  final String message;
  final String? filePath;
  final InsuranceShareFormat? format;

  const InsuranceShareResult({
    required this.completed,
    required this.cancelled,
    required this.message,
    this.filePath,
    this.format,
  });
}

class InsurancePdfDownloadResult {
  final String filePath;
  final String fileName;
  final Uint8List pdfBytes;

  const InsurancePdfDownloadResult({
    required this.filePath,
    required this.fileName,
    required this.pdfBytes,
  });
}

class InsuranceShareService {
  static final InsuranceShareService _instance =
      InsuranceShareService._internal();
  factory InsuranceShareService() => _instance;
  static InsuranceShareService get instance => _instance;

  InsuranceShareService._internal();

  InsuranceDirectoryProvider temporaryDirectoryProvider = getTemporaryDirectory;
  InsuranceDirectoryProvider documentsDirectoryProvider =
      getApplicationDocumentsDirectory;
  InsuranceShareParamsHandler shareHandler =
      (params) => SharePlus.instance.share(params);
  DateTime Function() nowProvider = DateTime.now;

  void resetTestHooks() {
    temporaryDirectoryProvider = getTemporaryDirectory;
    documentsDirectoryProvider = getApplicationDocumentsDirectory;
    shareHandler = (params) => SharePlus.instance.share(params);
    nowProvider = DateTime.now;
  }

  static String maskPolicyNumberValue(String policyNumber) =>
      InsurancePolicy.maskPolicyNumberValue(policyNumber);

  /// Normalizes characters so built-in PDF Helvetica renders cleanly without
  /// missing-glyph boxes or warnings.
  static String toPdfSafeText(String input) {
    final buffer = StringBuffer();
    for (final rune in input.runes) {
      switch (rune) {
        case 0x2022: // •
          buffer.write('*');
          break;
        case 0x2013: // –
        case 0x2014: // —
          buffer.write('-');
          break;
        case 0x2018: // ‘
        case 0x2019: // ’
          buffer.write("'");
          break;
        case 0x201C: // “
        case 0x201D: // ”
          buffer.write('"');
          break;
        case 0x2026: // …
          buffer.write('...');
          break;
        case 0x20AC: // €
          buffer.write('EUR');
          break;
        case 0x202F:
        case 0x00A0:
          buffer.write(' ');
          break;
        default:
          if ((rune >= 0x20 && rune <= 0x7E) ||
              rune == 0x09 ||
              rune == 0x0A ||
              rune == 0x0D ||
              (rune >= 0xA0 && rune <= 0xFF)) {
            buffer.writeCharCode(rune);
          } else {
            buffer.write('?');
          }
      }
    }
    return buffer.toString();
  }

  static String _sanitizeSlug(String raw) {
    final cleaned = raw
        .trim()
        .replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    if (cleaned.isEmpty) return 'Card';
    return cleaned.length > 28 ? cleaned.substring(0, 28) : cleaned;
  }

  static String buildFileName({
    required InsurancePolicy policy,
    required InsuranceShareSelection selection,
    required InsuranceShareFormat format,
    DateTime? now,
  }) {
    final stamp = DateFormat('yyyyMMdd_HHmmss').format(now ?? DateTime.now());
    final ext = format == InsuranceShareFormat.pdf ? 'pdf' : 'png';
    if (selection.includeProviderName &&
        policy.providerName.trim().isNotEmpty) {
      final slug = _sanitizeSlug(policy.providerName);
      return 'CareID_Insurance_${slug}_$stamp.$ext';
    }
    return 'CareID_Insurance_Card_$stamp.$ext';
  }

  Future<Uint8List?> _tryLoadLogoBytes() async {
    try {
      final data =
          await rootBundle.load('assets/images/care_id_logo_wordmark.png');
      return data.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }

  /// Builds a minimal disclosed-only text summary for preview or accessible
  /// copy; never includes unselected fields, tokens, IDs, or private URLs.
  String buildShareTextSummary({
    required InsurancePolicy policy,
    required InsuranceShareSelection selection,
  }) {
    if (!selection.hasAnyFieldSelected) {
      throw ArgumentError('At least one field must be selected to share.');
    }
    final fields = selection.buildDisclosedFields(policy);
    if (fields.isEmpty) {
      throw ArgumentError('Selected fields have no available policy data.');
    }

    final verificationLabel =
        policy.isVerified ? 'Verified Policy' : 'Self-Reported Card';
    final lines = <String>[
      'CareID Virtual Insurance Card ($verificationLabel)',
      for (final entry in fields) '${entry.key}: ${entry.value}',
    ];
    return lines.join('\n');
  }

  /// Generates a 1-page A4 CareID Virtual Insurance Card PDF containing ONLY
  /// the explicitly opted-in [selection] fields.
  Future<Uint8List> buildInsuranceCardPdfBytes({
    required InsurancePolicy policy,
    required InsuranceShareSelection selection,
    Uint8List? logoBytes,
    bool compress = true,
  }) async {
    if (!selection.hasAnyFieldSelected) {
      throw ArgumentError('At least one field must be selected to share.');
    }
    final fields = selection.buildDisclosedFields(policy);
    if (fields.isEmpty) {
      throw ArgumentError('Selected fields have no available policy data.');
    }

    final resolvedLogo = logoBytes ?? await _tryLoadLogoBytes();
    final generatedText = toPdfSafeText(
      DateFormat('dd MMM yyyy, hh:mm a').format(nowProvider().toLocal()),
    );
    final badgeText =
        policy.isVerified ? 'VERIFIED POLICY' : 'SELF-REPORTED CARD';

    final doc = pw.Document(
      compress: compress,
      title: 'CareID Virtual Insurance Card',
      creator: 'CareID Mobile',
    );

    const primaryPurple = PdfColor.fromInt(0xFF28006D);
    const accentIndigo = PdfColor.fromInt(0xFF3F1D8B);
    const accentTeal = PdfColor.fromInt(0xFF006971);
    const borderGrey = PdfColor.fromInt(0xFFD6DCE8);
    const mutedSlate = PdfColor.fromInt(0xFF494552);

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              // Header
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                children: [
                  pw.Row(
                    children: [
                      if (resolvedLogo != null)
                        pw.Container(
                          height: 28,
                          margin: const pw.EdgeInsets.only(right: 10),
                          child: pw.Image(pw.MemoryImage(resolvedLogo)),
                        ),
                      pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            'CareID Insurance',
                            style: pw.TextStyle(
                              fontSize: 18,
                              fontWeight: pw.FontWeight.bold,
                              color: primaryPurple,
                            ),
                          ),
                          pw.Text(
                            'Virtual Insurance Card',
                            style: const pw.TextStyle(
                              fontSize: 10,
                              color: mutedSlate,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: pw.BoxDecoration(
                      color: policy.isVerified
                          ? const PdfColor.fromInt(0xFFE0F7F4)
                          : const PdfColor.fromInt(0xFFEDE7F6),
                      borderRadius: pw.BorderRadius.circular(12),
                    ),
                    child: pw.Text(
                      badgeText,
                      style: pw.TextStyle(
                        fontSize: 9,
                        fontWeight: pw.FontWeight.bold,
                        color: policy.isVerified ? accentTeal : accentIndigo,
                      ),
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 24),

              // Virtual Insurance Card Block
              pw.Container(
                padding: const pw.EdgeInsets.all(24),
                decoration: pw.BoxDecoration(
                  gradient: const pw.LinearGradient(
                    colors: [primaryPurple, accentIndigo, accentTeal],
                    begin: pw.Alignment.topLeft,
                    end: pw.Alignment.bottomRight,
                  ),
                  borderRadius: pw.BorderRadius.circular(18),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Text(
                          'CAREID INSURANCE CARD',
                          style: pw.TextStyle(
                            fontSize: 10,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.white,
                            letterSpacing: 1.2,
                          ),
                        ),
                        pw.Text(
                          badgeText,
                          style: const pw.TextStyle(
                            fontSize: 9,
                            color: PdfColors.white,
                          ),
                        ),
                      ],
                    ),
                    pw.SizedBox(height: 16),
                    for (final entry in fields) ...[
                      pw.Text(
                        toPdfSafeText(entry.key.toUpperCase()),
                        style: const pw.TextStyle(
                          fontSize: 8.5,
                          color: PdfColor.fromInt(0xFFD8DDF5),
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        toPdfSafeText(entry.value),
                        style: pw.TextStyle(
                          fontSize: entry.key == 'Provider' ? 17 : 13,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.white,
                        ),
                      ),
                      pw.SizedBox(height: 12),
                    ],
                  ],
                ),
              ),
              pw.SizedBox(height: 24),

              // Disclosed Fields Summary Table
              pw.Container(
                padding: const pw.EdgeInsets.all(16),
                decoration: pw.BoxDecoration(
                  color: PdfColors.white,
                  border: pw.Border.all(color: borderGrey),
                  borderRadius: pw.BorderRadius.circular(12),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'DISCLOSED POLICY DETAILS',
                      style: pw.TextStyle(
                        fontSize: 10,
                        fontWeight: pw.FontWeight.bold,
                        color: primaryPurple,
                      ),
                    ),
                    pw.SizedBox(height: 10),
                    for (int i = 0; i < fields.length; i++) ...[
                      pw.Padding(
                        padding: const pw.EdgeInsets.symmetric(vertical: 5),
                        child: pw.Row(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.SizedBox(
                              width: 130,
                              child: pw.Text(
                                toPdfSafeText(fields[i].key),
                                style: const pw.TextStyle(
                                  fontSize: 10.5,
                                  color: mutedSlate,
                                ),
                              ),
                            ),
                            pw.Expanded(
                              child: pw.Text(
                                toPdfSafeText(fields[i].value),
                                style: pw.TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: pw.FontWeight.bold,
                                  color: const PdfColor.fromInt(0xFF0B1C30),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (i < fields.length - 1)
                        pw.Divider(color: borderGrey, height: 1),
                    ],
                  ],
                ),
              ),

              pw.Spacer(),

              // Privacy Notice Footer
              pw.Container(
                padding: const pw.EdgeInsets.only(top: 12),
                decoration: const pw.BoxDecoration(
                  border: pw.Border(top: pw.BorderSide(color: borderGrey)),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      'Shared selectively via CareID Mobile',
                      style: const pw.TextStyle(
                        fontSize: 9,
                        color: mutedSlate,
                      ),
                    ),
                    pw.Text(
                      'Generated $generatedText',
                      style: const pw.TextStyle(
                        fontSize: 9,
                        color: mutedSlate,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );

    return Uint8List.fromList(await doc.save());
  }

  /// Renders a high-contrast CareID Virtual Insurance Card PNG using `dart:ui`
  /// without `GoogleFonts` so it runs cleanly in headless `flutter test` and
  /// offline devices.
  Future<Uint8List> buildInsuranceCardPngBytes({
    required InsurancePolicy policy,
    required InsuranceShareSelection selection,
    double width = 1080,
    double height = 680,
  }) async {
    if (!selection.hasAnyFieldSelected) {
      throw ArgumentError('At least one field must be selected to share.');
    }
    final fields = selection.buildDisclosedFields(policy);
    if (fields.isEmpty) {
      throw ArgumentError('Selected fields have no available policy data.');
    }

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    // Outer white background
    canvas.drawRect(
      Rect.fromLTWH(0, 0, width, height),
      Paint()..color = const Color(0xFFF8F9FF),
    );

    // Card rounded rectangle with CareID gradient
    const margin = 36.0;
    final cardRect = Rect.fromLTWH(
      margin,
      margin,
      width - margin * 2,
      height - margin * 2,
    );
    final cardRRect = RRect.fromRectAndRadius(
      cardRect,
      const Radius.circular(32),
    );

    final gradientPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xFF28006D),
          Color(0xFF3F1D8B),
          Color(0xFF006971),
        ],
      ).createShader(cardRect);

    canvas.drawRRect(cardRRect, gradientPaint);

    // Subtle decorative highlight circle
    canvas.save();
    canvas.clipRRect(cardRRect);
    canvas.drawCircle(
      Offset(cardRect.right - 70, cardRect.top + 70),
      140,
      Paint()..color = Colors.white.withValues(alpha: 0.07),
    );
    canvas.restore();

    const innerPad = 44.0;
    final leftX = cardRect.left + innerPad;
    final maxTextWidth = cardRect.width - innerPad * 2;
    var cursorY = cardRect.top + innerPad;

    // Header title
    _paintText(
      canvas,
      text: 'CareID Insurance',
      offset: Offset(leftX, cursorY),
      maxWidth: maxTextWidth * 0.6,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 28,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.3,
      ),
    );

    // Verification pill (only VERIFIED when backend verificationStatus == VERIFIED)
    final badgeLabel =
        policy.isVerified ? 'VERIFIED POLICY' : 'SELF-REPORTED CARD';
    final badgePainter = TextPainter(
      text: TextSpan(
        text: badgeLabel,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 16,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
        ),
      ),
      textDirection: ui.TextDirection.ltr,
      maxLines: 1,
    )..layout();

    final pillW = badgePainter.width + 28;
    final pillH = badgePainter.height + 14;
    final pillRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        cardRect.right - innerPad - pillW,
        cursorY,
        pillW,
        pillH,
      ),
      const Radius.circular(999),
    );
    canvas.drawRRect(
      pillRect,
      Paint()
        ..color = policy.isVerified
            ? const Color(0xFF00BFA5).withValues(alpha: 0.35)
            : Colors.white.withValues(alpha: 0.16),
    );
    badgePainter.paint(
      canvas,
      Offset(pillRect.left + 14, pillRect.top + 7),
    );

    cursorY += 56;
    canvas.drawLine(
      Offset(leftX, cursorY),
      Offset(cardRect.right - innerPad, cursorY),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.2)
        ..strokeWidth = 1.2,
    );
    cursorY += 24;

    // Disclosed fields layout (provider prominent, remaining fields in 2-col grid)
    final remaining = <MapEntry<String, String>>[];
    for (final entry in fields) {
      if (entry.key == 'Provider') {
        _paintText(
          canvas,
          text: 'INSURANCE PROVIDER',
          offset: Offset(leftX, cursorY),
          maxWidth: maxTextWidth,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.72),
            fontSize: 15,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.8,
          ),
        );
        cursorY += 22;
        final usedHeight = _paintText(
          canvas,
          text: entry.value,
          offset: Offset(leftX, cursorY),
          maxWidth: maxTextWidth,
          maxLines: 2,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 32,
            fontWeight: FontWeight.w700,
          ),
        );
        cursorY += usedHeight + 24;
      } else {
        remaining.add(entry);
      }
    }

    final colWidth = (maxTextWidth - 28) / 2;
    for (int i = 0; i < remaining.length; i += 2) {
      final leftEntry = remaining[i];
      final rawRightEntry = (i + 1 < remaining.length) ? remaining[i + 1] : null;
      final isLeftWide = leftEntry.key == 'Coverage Details';

      if (isLeftWide) {
        _paintText(
          canvas,
          text: leftEntry.key.toUpperCase(),
          offset: Offset(leftX, cursorY),
          maxWidth: maxTextWidth,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.72),
            fontSize: 14,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.8,
          ),
        );
        final h = _paintText(
          canvas,
          text: leftEntry.value,
          offset: Offset(leftX, cursorY + 20),
          maxWidth: maxTextWidth,
          maxLines: 2,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 22,
            fontWeight: FontWeight.w600,
          ),
        );
        cursorY += h + 38;
        if (rawRightEntry != null) {
          i -= 1; // Render rawRightEntry on next row
        }
        continue;
      }

      final deferRightForWideCoverage =
          rawRightEntry?.key == 'Coverage Details';
      final rightEntry = deferRightForWideCoverage ? null : rawRightEntry;
      final leftColWidth = deferRightForWideCoverage ? maxTextWidth : colWidth;

      _paintText(
        canvas,
        text: leftEntry.key.toUpperCase(),
        offset: Offset(leftX, cursorY),
        maxWidth: leftColWidth,
        style: TextStyle(
          color: Colors.white.withValues(alpha: 0.72),
          fontSize: 14,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.8,
        ),
      );
      final leftH = _paintText(
        canvas,
        text: leftEntry.value,
        offset: Offset(leftX, cursorY + 20),
        maxWidth: leftColWidth,
        maxLines: 2,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 23,
          fontWeight: FontWeight.w700,
        ),
      );

      double rightH = 0;
      if (rightEntry != null) {
        final rightX = leftX + colWidth + 28;
        _paintText(
          canvas,
          text: rightEntry.key.toUpperCase(),
          offset: Offset(rightX, cursorY),
          maxWidth: colWidth,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.72),
            fontSize: 14,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.8,
          ),
        );
        rightH = _paintText(
          canvas,
          text: rightEntry.value,
          offset: Offset(rightX, cursorY + 20),
          maxWidth: colWidth,
          maxLines: 2,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 23,
            fontWeight: FontWeight.w700,
          ),
        );
      }

      final rowHeight = leftH > rightH ? leftH : rightH;
      cursorY += rowHeight + 40;
      if (deferRightForWideCoverage) {
        i -= 1; // Render Coverage Details full-width on next row
      }
    }

    // Footer inside card
    _paintText(
      canvas,
      text: 'Shared selectively via CareID Mobile',
      offset: Offset(leftX, cardRect.bottom - innerPad - 18),
      maxWidth: maxTextWidth,
      style: TextStyle(
        color: Colors.white.withValues(alpha: 0.68),
        fontSize: 15,
        fontWeight: FontWeight.w500,
      ),
    );

    final picture = recorder.endRecording();
    ui.Image? image;
    try {
      image = await picture.toImage(width.toInt(), height.toInt());
      final byteData =
          await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) {
        throw StateError('Failed to encode insurance card PNG bytes.');
      }
      return byteData.buffer.asUint8List();
    } finally {
      image?.dispose();
      picture.dispose();
    }
  }

  double _paintText(
    Canvas canvas, {
    required String text,
    required Offset offset,
    required double maxWidth,
    required TextStyle style,
    int maxLines = 1,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: ui.TextDirection.ltr,
      maxLines: maxLines,
      ellipsis: '...',
    )..layout(maxWidth: maxWidth);
    painter.paint(canvas, offset);
    return painter.height;
  }

  /// Generates a PNG or PDF virtual insurance card containing ONLY the opted-in
  /// fields, writes it to the temp directory, and opens the native share sheet.
  Future<InsuranceShareResult> shareInsuranceCard({
    required InsurancePolicy policy,
    required InsuranceShareSelection selection,
    required InsuranceShareFormat format,
    Rect? sharePositionOrigin,
  }) async {
    if (!selection.hasAnyFieldSelected) {
      return const InsuranceShareResult(
        completed: false,
        cancelled: false,
        message: 'Select at least one field to share.',
      );
    }

    final fields = selection.buildDisclosedFields(policy);
    if (fields.isEmpty) {
      return const InsuranceShareResult(
        completed: false,
        cancelled: false,
        message: 'No selected policy fields are available to share.',
      );
    }

    try {
      final now = nowProvider();
      final fileName = buildFileName(
        policy: policy,
        selection: selection,
        format: format,
        now: now,
      );
      final bytes = format == InsuranceShareFormat.pdf
          ? await buildInsuranceCardPdfBytes(
              policy: policy,
              selection: selection,
            )
          : await buildInsuranceCardPngBytes(
              policy: policy,
              selection: selection,
            );

      final tempDir = await temporaryDirectoryProvider();
      if (!tempDir.existsSync()) {
        tempDir.createSync(recursive: true);
      }
      final filePath = '${tempDir.path}${Platform.pathSeparator}$fileName';
      await File(filePath).writeAsBytes(bytes, flush: true);

      final mimeType =
          format == InsuranceShareFormat.pdf ? 'application/pdf' : 'image/png';
      final subject = selection.includeProviderName &&
              policy.providerName.trim().isNotEmpty
          ? 'CareID Insurance Card — ${policy.providerName.trim()}'
          : 'CareID Virtual Insurance Card';

      final result = await shareHandler(
        ShareParams(
          files: [
            XFile(
              filePath,
              mimeType: mimeType,
              name: fileName,
            ),
          ],
          subject: subject,
          sharePositionOrigin: sharePositionOrigin,
        ),
      );

      if (result.status == ShareResultStatus.dismissed) {
        return InsuranceShareResult(
          completed: false,
          cancelled: true,
          message: 'Share cancelled.',
          filePath: filePath,
          format: format,
        );
      }

      if (result.status == ShareResultStatus.unavailable) {
        return InsuranceShareResult(
          completed: false,
          cancelled: false,
          message: 'Share target is currently unavailable.',
          filePath: filePath,
          format: format,
        );
      }

      return InsuranceShareResult(
        completed: true,
        cancelled: false,
        message: 'Insurance card shared.',
        filePath: filePath,
        format: format,
      );
    } on MissingPluginException {
      return const InsuranceShareResult(
        completed: false,
        cancelled: false,
        message: 'Native share is unavailable on this platform.',
      );
    } catch (e) {
      return InsuranceShareResult(
        completed: false,
        cancelled: false,
        message: 'Unable to share insurance card: $e',
      );
    }
  }

  /// Generates and saves a CareID Virtual Insurance Card PDF to the documents
  /// directory.
  Future<InsurancePdfDownloadResult> downloadInsuranceCardPdf({
    required InsurancePolicy policy,
    required InsuranceShareSelection selection,
    Uint8List? logoBytes,
  }) async {
    final pdfBytes = await buildInsuranceCardPdfBytes(
      policy: policy,
      selection: selection,
      logoBytes: logoBytes,
    );
    final docsDir = await documentsDirectoryProvider();
    if (!docsDir.existsSync()) {
      docsDir.createSync(recursive: true);
    }
    final fileName = buildFileName(
      policy: policy,
      selection: selection,
      format: InsuranceShareFormat.pdf,
      now: nowProvider(),
    );
    final filePath = '${docsDir.path}${Platform.pathSeparator}$fileName';
    await File(filePath).writeAsBytes(pdfBytes, flush: true);
    return InsurancePdfDownloadResult(
      filePath: filePath,
      fileName: fileName,
      pdfBytes: pdfBytes,
    );
  }
}
