import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/record_detail_data.dart';

class RecordsFilterOptions {
  final String statusFilter; // 'All' | 'OCR Reviewed' | 'Awaiting Review' | 'Verified'
  final bool sortOldestFirst;

  const RecordsFilterOptions({
    this.statusFilter = 'All',
    this.sortOldestFirst = false,
  });

  bool get isActive => statusFilter != 'All' || sortOldestFirst;

  RecordsFilterOptions copyWith({
    String? statusFilter,
    bool? sortOldestFirst,
  }) {
    return RecordsFilterOptions(
      statusFilter: statusFilter ?? this.statusFilter,
      sortOldestFirst: sortOldestFirst ?? this.sortOldestFirst,
    );
  }
}

bool matchesRecordsStatusFilter(
  RecordDetailData rec,
  RecordsFilterOptions options,
) {
  final sf = options.statusFilter;
  if (sf == 'All') return true;
  final notesUpper = rec.doctorObservations.toUpperCase();
  final ocrUpper = (rec.ocrUploadStatus ?? '').toUpperCase();
  final isOcrReviewed =
      rec.verificationBadgeLabel == 'OCR Reviewed' ||
      rec.sourceType.toLowerCase().contains('ocr') ||
      notesUpper.contains('[OCR-VERIFIED:') ||
      ocrUpper == 'APPROVED' ||
      ocrUpper == 'AUTO_APPROVED' ||
      ocrUpper == 'OCR_REVIEWED';
  final isVerified =
      rec.isVerified || rec.verificationBadgeLabel == 'Clinician Verified';
  if (sf == 'OCR Reviewed') {
    return !rec.isOcrPendingItem && isOcrReviewed;
  }
  if (sf == 'Verified') {
    return isVerified;
  }
  if (sf == 'Awaiting Review') {
    return rec.isOcrPendingItem || (!isOcrReviewed && !isVerified);
  }
  return true;
}

List<RecordDetailData> applyRecordsSort(
  List<RecordDetailData> records,
  RecordsFilterOptions options,
) {
  if (!options.sortOldestFirst) return records;
  return records.reversed.toList();
}

Future<void> showRecordsFilterModal(
  BuildContext context, {
  required RecordsFilterOptions current,
  required ValueChanged<RecordsFilterOptions> onApply,
}) async {
  String tempStatus = current.statusFilter;
  bool tempOldest = current.sortOldestFirst;

  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setModalState) {
          const statuses = [
            'All',
            'OCR Reviewed',
            'Awaiting Review',
            'Verified',
          ];
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Filter & Sort Records',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF0B1C30),
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          onApply(const RecordsFilterOptions());
                          Navigator.pop(ctx);
                        },
                        child: Text(
                          'Clear Filters',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF006971),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Review Status',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF494552),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: statuses.map((s) {
                      final selected = tempStatus == s;
                      return ChoiceChip(
                        label: Text(s),
                        selected: selected,
                        selectedColor: const Color(0xFF28006D),
                        labelStyle: GoogleFonts.plusJakartaSans(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: selected
                              ? Colors.white
                              : const Color(0xFF0B1C30),
                        ),
                        onSelected: (_) {
                          setModalState(() => tempStatus = s);
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Sort Order',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF494552),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('Newest First'),
                        selected: !tempOldest,
                        selectedColor: const Color(0xFF006971),
                        labelStyle: GoogleFonts.plusJakartaSans(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: !tempOldest
                              ? Colors.white
                              : const Color(0xFF0B1C30),
                        ),
                        onSelected: (_) {
                          setModalState(() => tempOldest = false);
                        },
                      ),
                      ChoiceChip(
                        label: const Text('Oldest First'),
                        selected: tempOldest,
                        selectedColor: const Color(0xFF006971),
                        labelStyle: GoogleFonts.plusJakartaSans(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: tempOldest
                              ? Colors.white
                              : const Color(0xFF0B1C30),
                        ),
                        onSelected: (_) {
                          setModalState(() => tempOldest = true);
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () {
                        onApply(
                          RecordsFilterOptions(
                            statusFilter: tempStatus,
                            sortOldestFirst: tempOldest,
                          ),
                        );
                        Navigator.pop(ctx);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF28006D),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        'Apply Filters',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}
