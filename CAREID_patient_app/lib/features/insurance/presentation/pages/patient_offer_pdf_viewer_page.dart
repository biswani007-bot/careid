import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:open_filex/open_filex.dart';
import 'package:printing/printing.dart';
import '../../data/treatment_offer_api_service.dart';

class PatientOfferPdfViewerPage extends StatelessWidget {
  final String offerId;
  final String offerNumber;
  final Uint8List pdfBytes;

  const PatientOfferPdfViewerPage({
    super.key,
    required this.offerId,
    required this.offerNumber,
    required this.pdfBytes,
  });

  Future<void> _downloadAndOpen(BuildContext context) async {
    try {
      final file = await TreatmentOfferApiService.instance.downloadOfferPdfFile(
        offerId: offerId,
        offerNumber: offerNumber,
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Saved ${file.uri.pathSegments.last}'),
          backgroundColor: const Color(0xFF00696B),
          action: SnackBarAction(
            label: 'Open',
            textColor: Colors.white,
            onPressed: () => OpenFilex.open(file.path),
          ),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: const Color(0xFFB91C1C),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final safeRef = offerNumber.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '');
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FF),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 18,
            color: Color(0xFF0B1C30),
          ),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          'Accepted Offer • $offerNumber',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF28006D),
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Download Accepted Offer PDF',
            icon: const Icon(Icons.download_rounded, color: Color(0xFF28006D)),
            onPressed: () => _downloadAndOpen(context),
          ),
        ],
      ),
      body: PdfPreview(
        build: (_) async => pdfBytes,
        pdfFileName: 'careid-treatment-offer-$safeRef-patient.pdf',
        allowPrinting: true,
        allowSharing: true,
        canChangeOrientation: false,
        canChangePageFormat: false,
        canDebug: false,
        loadingWidget: const Center(
          child: CircularProgressIndicator(color: Color(0xFF28006D)),
        ),
      ),
    );
  }
}
