import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

class QrPdfDownloadResult {
  final String filePath;
  final String fileName;
  final String qrUrl;
  final Uint8List pdfBytes;

  const QrPdfDownloadResult({
    required this.filePath,
    required this.fileName,
    required this.qrUrl,
    required this.pdfBytes,
  });
}

class QrShareActionResult {
  final bool completed;
  final bool cancelled;
  final String message;

  const QrShareActionResult({
    required this.completed,
    required this.cancelled,
    required this.message,
  });
}

typedef DirectoryProvider = Future<Directory> Function();
typedef ShareParamsHandler = Future<ShareResult> Function(ShareParams params);
typedef OpenPdfHandler = Future<OpenResult> Function(String filePath, {String? type});

class QrPdfAndShareService {
  static final QrPdfAndShareService _instance = QrPdfAndShareService._internal();
  factory QrPdfAndShareService() => _instance;
  static QrPdfAndShareService get instance => _instance;

  QrPdfAndShareService._internal();

  /// Dependency-injection hooks for deterministic unit & widget testing.
  DirectoryProvider documentsDirectoryProvider = getApplicationDocumentsDirectory;
  DirectoryProvider temporaryDirectoryProvider = getTemporaryDirectory;
  ShareParamsHandler shareHandler = (params) => SharePlus.instance.share(params);
  OpenPdfHandler openFileHandler =
      (filePath, {String? type}) => OpenFilex.open(filePath, type: type);

  void resetTestHooks() {
    documentsDirectoryProvider = getApplicationDocumentsDirectory;
    temporaryDirectoryProvider = getTemporaryDirectory;
    shareHandler = (params) => SharePlus.instance.share(params);
    openFileHandler =
        (filePath, {String? type}) => OpenFilex.open(filePath, type: type);
  }

  /// Purges cached `CareID_QR_*.pdf` and `careid_qr_*.png` files from disk
  /// across both documents and temporary directories on logout or account switch.
  Future<void> purgeCachedQrFilesOnDisk() async {
    Future<void> purgeDir(DirectoryProvider provider) async {
      try {
        final dir = await provider();
        if (!dir.existsSync()) return;
        await for (final entity in dir.list(followLinks: false)) {
          if (entity is! File) continue;
          final name = entity.uri.pathSegments.isNotEmpty
              ? entity.uri.pathSegments.last
              : entity.path.split(Platform.pathSeparator).last;
          final isCareIdPdf =
              name.startsWith('CareID_QR_') && name.endsWith('.pdf');
          final isCareIdPng =
              name.startsWith('careid_qr_') && name.endsWith('.png');
          if (isCareIdPdf || isCareIdPng) {
            try {
              if (entity.existsSync()) {
                await entity.delete();
              }
            } catch (_) {}
          }
        }
      } catch (_) {}
    }

    await purgeDir(documentsDirectoryProvider);
    await purgeDir(temporaryDirectoryProvider);
  }

  static String sanitizeCareIdForFilename(String careIdNumber) {
    final cleaned = careIdNumber
        .trim()
        .replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return cleaned.isNotEmpty ? cleaned : 'PATIENT';
  }

  static String buildPdfFileName({
    required String careIdNumber,
    DateTime? now,
  }) {
    final datePart = DateFormat('yyyyMMdd').format(now ?? DateTime.now());
    final safeCareId = sanitizeCareIdForFilename(careIdNumber);
    return 'CareID_QR_${safeCareId}_$datePart.pdf';
  }

  Future<Uint8List?> _tryLoadLogoBytes() async {
    try {
      final data = await rootBundle.load('assets/images/care_id_logo_wordmark.png');
      return data.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }

  /// Generates a 1-page A4 PDF containing CareID branding, "Secure Health Identity",
  /// patient name, CareID number, large centered vector QR of [qrUrl], timestamps,
  /// scanning instructions, and privacy notice. Never embeds DOB, blood group,
  /// mobile, email, or address as readable text.
  Future<Uint8List> buildQrPdfBytes({
    required String qrUrl,
    required String patientName,
    required String careIdNumber,
    DateTime? issuedAt,
    DateTime? expiresAt,
    Uint8List? logoBytes,
  }) async {
    final trimmedUrl = qrUrl.trim();
    if (trimmedUrl.isEmpty) {
      throw ArgumentError('Cannot generate QR PDF without an active QR URL.');
    }

    final resolvedLogo = logoBytes ?? await _tryLoadLogoBytes();
    final safeName =
        patientName.trim().isNotEmpty ? patientName.trim() : 'Not provided';
    final safeCareId =
        careIdNumber.trim().isNotEmpty ? careIdNumber.trim() : 'Not provided';

    final timeFormatter = DateFormat('dd MMM yyyy, hh:mm a');
    final generatedText = issuedAt != null
        ? timeFormatter.format(issuedAt.toLocal())
        : timeFormatter.format(DateTime.now());
    final expiresText = expiresAt != null
        ? timeFormatter.format(expiresAt.toLocal())
        : '24 hours from issue';

    final doc = pw.Document(
      title: 'CareID Secure Health Identity',
      author: 'CareID',
    );

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              // Branding & Heading
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                children: [
                  pw.Container(
                    width: double.infinity,
                    padding: const pw.EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 16,
                    ),
                    decoration: pw.BoxDecoration(
                      color: PdfColor.fromHex('#F8F9FF'),
                      borderRadius: pw.BorderRadius.circular(14),
                      border: pw.Border.all(
                        color: PdfColor.fromHex('#CBC4D4'),
                        width: 1,
                      ),
                    ),
                    child: pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: pw.CrossAxisAlignment.center,
                      children: [
                        pw.Row(
                          crossAxisAlignment: pw.CrossAxisAlignment.center,
                          children: [
                            if (resolvedLogo != null)
                              pw.Image(
                                pw.MemoryImage(resolvedLogo),
                                height: 22,
                                fit: pw.BoxFit.contain,
                              )
                            else
                              pw.Text(
                                'CareID',
                                style: pw.TextStyle(
                                  fontSize: 20,
                                  fontWeight: pw.FontWeight.bold,
                                  color: PdfColor.fromHex('#28006D'),
                                ),
                              ),
                          ],
                        ),
                        pw.Container(
                          padding: const pw.EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: pw.BoxDecoration(
                            color: PdfColor.fromHex('#75F2FE'),
                            borderRadius: pw.BorderRadius.circular(12),
                          ),
                          child: pw.Text(
                            'VERIFIED QR PASS',
                            style: pw.TextStyle(
                              fontSize: 9,
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColor.fromHex('#006D76'),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  pw.SizedBox(height: 18),
                  pw.Text(
                    'Secure Health Identity',
                    style: pw.TextStyle(
                      fontSize: 22,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColor.fromHex('#28006D'),
                    ),
                  ),
                  pw.SizedBox(height: 14),
                  pw.Text(
                    safeName,
                    textAlign: pw.TextAlign.center,
                    style: pw.TextStyle(
                      fontSize: 18,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColor.fromHex('#0B1C30'),
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    'CareID: $safeCareId',
                    textAlign: pw.TextAlign.center,
                    style: pw.TextStyle(
                      fontSize: 12,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColor.fromHex('#494552'),
                    ),
                  ),
                ],
              ),

              // Large Centered Vector QR with Quiet Zone
              pw.Container(
                padding: const pw.EdgeInsets.all(20),
                decoration: pw.BoxDecoration(
                  color: PdfColors.white,
                  borderRadius: pw.BorderRadius.circular(16),
                  border: pw.Border.all(
                    color: PdfColor.fromHex('#28006D'),
                    width: 1.5,
                  ),
                ),
                child: pw.BarcodeWidget(
                  barcode: pw.Barcode.qrCode(
                    errorCorrectLevel: pw.BarcodeQRCorrectionLevel.medium,
                  ),
                  data: trimmedUrl,
                  width: 230,
                  height: 230,
                  color: PdfColors.black,
                  backgroundColor: PdfColors.white,
                  drawText: false,
                ),
              ),

              // Metadata, Instructions & Privacy Notice
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                children: [
                  pw.Container(
                    padding: const pw.EdgeInsets.all(14),
                    decoration: pw.BoxDecoration(
                      color: PdfColor.fromHex('#F8F9FF'),
                      borderRadius: pw.BorderRadius.circular(12),
                      border: pw.Border.all(
                        color: PdfColor.fromHex('#CBC4D4'),
                        width: 1,
                      ),
                    ),
                    child: pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Expanded(
                          child: pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              pw.Text(
                                'GENERATED',
                                style: pw.TextStyle(
                                  fontSize: 8,
                                  fontWeight: pw.FontWeight.bold,
                                  color: PdfColor.fromHex('#494552'),
                                ),
                              ),
                              pw.SizedBox(height: 3),
                              pw.Text(
                                generatedText,
                                style: pw.TextStyle(
                                  fontSize: 11,
                                  fontWeight: pw.FontWeight.bold,
                                  color: PdfColor.fromHex('#0B1C30'),
                                ),
                              ),
                            ],
                          ),
                        ),
                        pw.SizedBox(width: 16),
                        pw.Expanded(
                          child: pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              pw.Text(
                                'EXPIRES',
                                style: pw.TextStyle(
                                  fontSize: 8,
                                  fontWeight: pw.FontWeight.bold,
                                  color: PdfColor.fromHex('#494552'),
                                ),
                              ),
                              pw.SizedBox(height: 3),
                              pw.Text(
                                expiresText,
                                style: pw.TextStyle(
                                  fontSize: 11,
                                  fontWeight: pw.FontWeight.bold,
                                  color: PdfColor.fromHex('#0B1C30'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  pw.SizedBox(height: 14),
                  pw.Text(
                    'Scanning Instructions: Point any smartphone camera at this QR code to open the secure CareID verification page.',
                    textAlign: pw.TextAlign.center,
                    style: pw.TextStyle(
                      fontSize: 10,
                      color: PdfColor.fromHex('#0B1C30'),
                    ),
                  ),
                  pw.SizedBox(height: 10),
                  pw.Container(
                    padding: const pw.EdgeInsets.all(12),
                    decoration: pw.BoxDecoration(
                      color: PdfColor.fromHex('#E5EEFF'),
                      borderRadius: pw.BorderRadius.circular(10),
                    ),
                    child: pw.Text(
                      'Anyone with this QR code or its link can view the information you enable until you disable sharing or the QR expires.',
                      textAlign: pw.TextAlign.center,
                      style: pw.TextStyle(
                        fontSize: 9,
                        color: PdfColor.fromHex('#494552'),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );

    return Uint8List.fromList(await doc.save());
  }

  /// Generates & writes a 1-page A4 PDF named `CareID_QR_<CareID>_<YYYYMMDD>.pdf`
  /// into app documents directory.
  Future<QrPdfDownloadResult> downloadQrPdf({
    required String qrUrl,
    required String patientName,
    required String careIdNumber,
    DateTime? issuedAt,
    DateTime? expiresAt,
    DateTime? now,
  }) async {
    final pdfBytes = await buildQrPdfBytes(
      qrUrl: qrUrl,
      patientName: patientName,
      careIdNumber: careIdNumber,
      issuedAt: issuedAt,
      expiresAt: expiresAt,
    );

    final dir = await documentsDirectoryProvider();
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }

    final fileName = buildPdfFileName(careIdNumber: careIdNumber, now: now);
    final filePath = '${dir.path}${Platform.pathSeparator}$fileName';
    final file = File(filePath);
    await file.writeAsBytes(pdfBytes, flush: true);

    return QrPdfDownloadResult(
      filePath: filePath,
      fileName: fileName,
      qrUrl: qrUrl.trim(),
      pdfBytes: pdfBytes,
    );
  }

  /// Opens a saved PDF file with Android-compatible FileProvider / OpenFilex.
  Future<String?> openPdf(String filePath) async {
    try {
      final result = await openFileHandler(filePath, type: 'application/pdf');
      switch (result.type) {
        case ResultType.done:
          return null;
        case ResultType.noAppToOpen:
          return 'No PDF viewer app is installed on this device.';
        case ResultType.permissionDenied:
          return 'Storage permission denied while opening the PDF.';
        case ResultType.fileNotFound:
          return 'Saved PDF file could not be found. Please download again.';
        case ResultType.error:
          return result.message.isNotEmpty
              ? result.message
              : 'Unable to open PDF viewer.';
      }
    } catch (e) {
      return 'Unable to open PDF: $e';
    }
  }

  /// Renders a high-contrast 1024x1024 PNG of [qrUrl] with generous quiet zone.
  Future<Uint8List> generateQrPngBytes(
    String qrUrl, {
    double size = 1024,
  }) async {
    final trimmed = qrUrl.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Cannot render QR PNG without an active QR URL.');
    }

    final painter = QrPainter(
      data: trimmed,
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

    const quietZone = 72.0;
    final qrDrawSize = size - (quietZone * 2);

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final whitePaint = Paint()..color = Colors.white;
    canvas.drawRect(Rect.fromLTWH(0, 0, size, size), whitePaint);
    canvas.save();
    canvas.translate(quietZone, quietZone);
    painter.paint(canvas, Size(qrDrawSize, qrDrawSize));
    canvas.restore();

    final picture = recorder.endRecording();
    final image = await picture.toImage(size.toInt(), size.toInt());
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) {
      throw StateError('Failed to encode QR image bytes.');
    }
    return byteData.buffer.asUint8List();
  }

  /// Shares the active QR as a PNG image without regenerating tokens or
  /// attaching full patient profile details.
  Future<QrShareActionResult> shareQrImage({
    required String qrUrl,
    required String careIdNumber,
    Rect? sharePositionOrigin,
  }) async {
    try {
      final pngBytes = await generateQrPngBytes(qrUrl);
      final tempDir = await temporaryDirectoryProvider();
      if (!tempDir.existsSync()) {
        tempDir.createSync(recursive: true);
      }
      final safeId = sanitizeCareIdForFilename(careIdNumber);
      final filePath =
          '${tempDir.path}${Platform.pathSeparator}careid_qr_$safeId.png';
      await File(filePath).writeAsBytes(pngBytes, flush: true);

      final result = await shareHandler(
        ShareParams(
          files: [
            XFile(
              filePath,
              mimeType: 'image/png',
              name: 'careid_qr_$safeId.png',
            ),
          ],
          subject: 'CareID QR Code',
          sharePositionOrigin: sharePositionOrigin,
        ),
      );

      if (result.status == ShareResultStatus.dismissed) {
        return const QrShareActionResult(
          completed: false,
          cancelled: true,
          message: 'Share cancelled.',
        );
      }
      return const QrShareActionResult(
        completed: true,
        cancelled: false,
        message: 'QR image shared.',
      );
    } on MissingPluginException {
      return const QrShareActionResult(
        completed: false,
        cancelled: false,
        message: 'Native share is unavailable on this platform.',
      );
    } catch (e) {
      return QrShareActionResult(
        completed: false,
        cancelled: false,
        message: 'Unable to share QR image: $e',
      );
    }
  }

  /// Shares the CareID QR PDF using the exact active [qrUrl] without
  /// regenerating tokens or attaching full patient profile details.
  Future<QrShareActionResult> shareQrPdf({
    required String qrUrl,
    required String patientName,
    required String careIdNumber,
    DateTime? issuedAt,
    DateTime? expiresAt,
    String? existingPdfPath,
    String? existingPdfQrUrl,
    Rect? sharePositionOrigin,
  }) async {
    try {
      String pdfPath;
      final fileName = buildPdfFileName(careIdNumber: careIdNumber);
      if (existingPdfPath != null &&
          existingPdfQrUrl == qrUrl.trim() &&
          File(existingPdfPath).existsSync()) {
        pdfPath = existingPdfPath;
      } else {
        final pdfBytes = await buildQrPdfBytes(
          qrUrl: qrUrl,
          patientName: patientName,
          careIdNumber: careIdNumber,
          issuedAt: issuedAt,
          expiresAt: expiresAt,
        );
        final tempDir = await temporaryDirectoryProvider();
        if (!tempDir.existsSync()) {
          tempDir.createSync(recursive: true);
        }
        pdfPath = '${tempDir.path}${Platform.pathSeparator}$fileName';
        await File(pdfPath).writeAsBytes(pdfBytes, flush: true);
      }

      final result = await shareHandler(
        ShareParams(
          files: [
            XFile(
              pdfPath,
              mimeType: 'application/pdf',
              name: fileName,
            ),
          ],
          subject: 'CareID Secure Health Identity PDF',
          sharePositionOrigin: sharePositionOrigin,
        ),
      );

      if (result.status == ShareResultStatus.dismissed) {
        return const QrShareActionResult(
          completed: false,
          cancelled: true,
          message: 'Share cancelled.',
        );
      }
      return const QrShareActionResult(
        completed: true,
        cancelled: false,
        message: 'QR PDF shared.',
      );
    } on MissingPluginException {
      return const QrShareActionResult(
        completed: false,
        cancelled: false,
        message: 'Native share is unavailable on this platform.',
      );
    } catch (e) {
      return QrShareActionResult(
        completed: false,
        cancelled: false,
        message: 'Unable to share QR PDF: $e',
      );
    }
  }
}
