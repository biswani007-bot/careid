import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/theme/app_colors.dart';

/// Clean Google Wallet-inspired Digital Document Card for CareID.
/// Retains CareID's clinical brand identity while presenting structured document fields,
/// category badges, uncertainty states, and explicit persistence triggers.
class CareIdWalletDocumentCard extends StatelessWidget {
  final String category; // 'INSURANCE', 'HEALTH_RECORD', 'DENTAL', 'VISION', 'IDENTITY', 'TRANSPORT', 'OTHER'
  final String title;
  final String? subtitle;
  final String? documentDate;
  final String? issuer;
  final double? confidence;
  final Uint8List? imageBytes;
  final List<Map<String, dynamic>> fields; // [{ 'label': 'Policy No', 'value': 'POL-123', 'isSensitive': false, 'isUncertain': false }]
  final VoidCallback? onSave;
  final VoidCallback? onEdit;
  final VoidCallback? onRetake;
  final VoidCallback? onViewImage;
  final bool isSaving;

  const CareIdWalletDocumentCard({
    super.key,
    required this.category,
    required this.title,
    this.subtitle,
    this.documentDate,
    this.issuer,
    this.confidence,
    this.imageBytes,
    this.fields = const [],
    this.onSave,
    this.onEdit,
    this.onRetake,
    this.onViewImage,
    this.isSaving = false,
  });

  Color _getCategoryPrimaryColor() {
    switch (category.toUpperCase()) {
      case 'INSURANCE':
        return const Color(0xFF0284C7); // Sky Blue
      case 'HEALTH_RECORD':
      case 'GENERAL_MEDICAL':
        return const Color(0xFF0D9488); // Teal
      case 'LAB_REPORT':
        return const Color(0xFF0284C7); // Diagnostic Blue
      case 'CLINICAL_NOTE':
        return const Color(0xFF28006D); // Clinical Indigo
      case 'PET':
        return const Color(0xFF00696B); // Veterinary Teal
      case 'DENTAL':
        return const Color(0xFFD97706); // Amber
      case 'VISION':
        return const Color(0xFF7C3AED); // Indigo / Purple
      case 'IDENTITY':
        return const Color(0xFF2563EB); // Royal Blue
      case 'TRANSPORT':
        return const Color(0xFF059669); // Emerald
      default:
        return const Color(0xFF475569); // Slate
    }
  }

  IconData _getCategoryIcon() {
    switch (category.toUpperCase()) {
      case 'INSURANCE':
        return Icons.verified_user_outlined;
      case 'HEALTH_RECORD':
      case 'GENERAL_MEDICAL':
        return Icons.medical_services_outlined;
      case 'LAB_REPORT':
        return Icons.biotech_outlined;
      case 'CLINICAL_NOTE':
        return Icons.assignment_outlined;
      case 'PET':
        return Icons.pets_rounded;
      case 'DENTAL':
        return Icons.sentiment_satisfied_alt_outlined;
      case 'VISION':
        return Icons.visibility_outlined;
      case 'IDENTITY':
        return Icons.badge_outlined;
      case 'TRANSPORT':
        return Icons.directions_transit_outlined;
      default:
        return Icons.description_outlined;
    }
  }

  String _formatCategoryLabel() {
    switch (category.toUpperCase()) {
      case 'INSURANCE':
        return 'INSURANCE POLICY CARD';
      case 'HEALTH_RECORD':
      case 'GENERAL_MEDICAL':
        return 'MEDICAL HEALTH REPORT';
      case 'LAB_REPORT':
        return 'DIAGNOSTIC LAB REPORT';
      case 'CLINICAL_NOTE':
        return 'CLINICAL CONSULTATION NOTE';
      case 'PET':
        return 'PET VETERINARY RECORD';
      case 'DENTAL':
        return 'DENTAL PROCEDURE RECORD';
      case 'VISION':
        return 'OPTOMETRY PRESCRIPTION';
      case 'IDENTITY':
        return 'VERIFIED IDENTITY CARD';
      case 'TRANSPORT':
        return 'TRANSIT TRAVEL PASS';
      default:
        return 'DOCUMENT RECORD';
    }
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = _getCategoryPrimaryColor();
    final icon = _getCategoryIcon();
    final categoryLabel = _formatCategoryLabel();

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: primaryColor.withOpacity(0.2), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: primaryColor.withOpacity(0.08),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header Card Section (Wallet Gradient Banner)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  primaryColor,
                  primaryColor.withOpacity(0.85),
                ],
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LayoutBuilder(
                  builder: (context, constraints) => Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: constraints.maxWidth),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.2),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(icon, color: Colors.white, size: 20),
                            ),
                            const SizedBox(width: 10),
                            Flexible(
                              child: Text(
                                categoryLabel,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.plusJakartaSans(
                                  color: Colors.white.withValues(alpha: 0.9),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1.0,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (confidence != null)
                        ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: constraints.maxWidth),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.auto_awesome, color: Color(0xFF75F2FE), size: 12),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    'AI Verified',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.plusJakartaSans(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  title,
                  style: GoogleFonts.plusJakartaSans(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (issuer != null && issuer!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    issuer!,
                    style: GoogleFonts.plusJakartaSans(
                      color: Colors.white.withOpacity(0.85),
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
                if (documentDate != null && documentDate!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(Icons.calendar_today_outlined, color: Colors.white.withValues(alpha: 0.7), size: 13),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Date: $documentDate',
                          style: GoogleFonts.plusJakartaSans(
                            color: Colors.white.withValues(alpha: 0.75),
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),

          // Structured Details Section
          if (fields.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'EXTRACTED INFORMATION',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF64748B),
                      letterSpacing: 1.1,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ...fields.map((f) {
                    final label = f['label']?.toString() ?? '';
                    final value = f['value']?.toString() ?? '';
                    final isSensitive = f['isSensitive'] == true;
                    final isUncertain = f['isUncertain'] == true;

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 4,
                            child: Text(
                              label,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13,
                                color: const Color(0xFF64748B),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 6,
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    value,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: isSensitive
                                          ? const Color(0xFF1E293B)
                                          : const Color(0xFF0F172A),
                                    ),
                                  ),
                                ),
                                if (isUncertain)
                                  const Tooltip(
                                    message: 'Field requires manual verification',
                                    child: Icon(Icons.info_outline, size: 16, color: Color(0xFFD97706)),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ],
              ),
            ),

          // Original Document Preview Pill
          if (imageBytes != null && onViewImage != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: OutlinedButton.icon(
                onPressed: onViewImage,
                icon: const Icon(Icons.image_outlined, size: 18),
                label: const Text('View Original Captured Image'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF334155),
                  side: const BorderSide(color: Color(0xFFCBD5E1)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),

          const SizedBox(height: 16),

          // Bottom Action Bar
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            color: const Color(0xFFF8FAFC),
            child: Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (onRetake != null)
                  IconButton(
                    onPressed: onRetake,
                    icon: const Icon(Icons.refresh, color: Color(0xFF64748B)),
                    tooltip: 'Retake Document',
                  ),
                if (onEdit != null)
                  OutlinedButton.icon(
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: const Text('Edit'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF0F172A),
                      side: const BorderSide(color: Color(0xFFCBD5E1)),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                if (onSave != null)
                  ElevatedButton.icon(
                    onPressed: isSaving ? null : onSave,
                    icon: isSaving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.save_outlined, size: 18),
                    label: Text(
                      isSaving ? 'Saving...' : 'Save to CareID',
                      style: GoogleFonts.plusJakartaSans(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryColor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                      elevation: 1,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
