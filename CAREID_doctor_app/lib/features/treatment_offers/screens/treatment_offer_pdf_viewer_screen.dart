import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import '../../../core/theme/app_colors.dart';

class TreatmentOfferPdfViewerScreen extends StatelessWidget {
  final String offerNumber;
  final Uint8List pdfBytes;

  const TreatmentOfferPdfViewerScreen({
    super.key,
    required this.offerNumber,
    required this.pdfBytes,
  });

  Future<void> _saveToDevice(BuildContext context) async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final safeRef = offerNumber.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '');
      final file = File('${dir.path}/careid-treatment-offer-$safeRef.pdf');
      await file.writeAsBytes(pdfBytes, flush: true);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Saved PDF: careid-treatment-offer-$safeRef.pdf'),
          backgroundColor: const Color(0xFF00696B),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to save PDF: ${e.toString().replaceFirst('Exception: ', '')}'),
          backgroundColor: AppColors.criticalRed,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final safeRef = offerNumber.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '');
    return Scaffold(
      backgroundColor: AppColors.surfaceMuted,
      appBar: AppBar(
        backgroundColor: AppColors.surfaceWhite,
        elevation: 0.5,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 18,
            color: AppColors.textPrimary,
          ),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          'Offer PDF • $offerNumber',
          style: const TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Download PDF',
            icon: const Icon(Icons.download_rounded, color: AppColors.primaryPurple),
            onPressed: () => _saveToDevice(context),
          ),
        ],
      ),
      body: PdfPreview(
        build: (_) async => pdfBytes,
        pdfFileName: 'careid-treatment-offer-$safeRef.pdf',
        allowPrinting: true,
        allowSharing: true,
        canChangeOrientation: false,
        canChangePageFormat: false,
        canDebug: false,
        loadingWidget: const Center(
          child: CircularProgressIndicator(color: AppColors.primaryPurple),
        ),
      ),
    );
  }
}
