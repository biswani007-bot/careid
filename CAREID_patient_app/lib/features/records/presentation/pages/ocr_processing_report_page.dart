import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:care_id_patient_app/core/routing/app_routes.dart';
import 'package:care_id_patient_app/core/widgets/care_id_bottom_nav_bar.dart';
import 'package:care_id_patient_app/features/records/data/health_records_service.dart';
import 'package:care_id_patient_app/features/records/data/ocr_document_fields.dart';
import '../../../insurance/data/insurance_service.dart';

/// OCR Processing - Report (Figma node 20:32321)
class OcrProcessingReportPage extends StatefulWidget {
  const OcrProcessingReportPage({super.key});

  @override
  State<OcrProcessingReportPage> createState() => _OcrProcessingReportPageState();
}

class _OcrProcessingReportPageState extends State<OcrProcessingReportPage>
    with SingleTickerProviderStateMixin {
  late AnimationController _progressController;
  late Animation<double> _progressAnimation;
  Timer? _pollingTimer;
  String? _jobId;
  bool _isProcessing = false;
  bool _hasStartedInitialRun = false;
  String? _pollErrorMessage;
  bool _hasNoDocument = false;
  bool _extracted = false;
  Future<void> Function()? _retryExtraction;

  @override
  void initState() {
    super.initState();
    _progressController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2500),
    );

    _progressAnimation = Tween<double>(begin: 0.15, end: 0.75).animate(
      CurvedAnimation(
        parent: _progressController,
        curve: Curves.easeInOut,
      ),
    );

    _progressController.forward();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final args = ModalRoute.of(context)?.settings.arguments;
    if (!_hasStartedInitialRun) {
      _hasStartedInitialRun = true;
      if (args is Map && args['jobId'] != null) {
        _isProcessing = true;
        _jobId = args['jobId'].toString();
        _startRealJobPolling(_jobId!);
      } else if (args is Map && args['attachmentId'] != null) {
        _isProcessing = true;
        _submitLiveOcrJobForAttachment(
          args['attachmentId'].toString(),
          (args['documentType'] ?? args['subCategory'])?.toString() ?? 'LAB_REPORT',
        );
      } else if (args is Map && args['fileBytes'] is List<int>) {
        final explicitCat = args['category']?.toString();
        final resolvedDocType =
            (args['documentType'] ?? args['subCategory'])?.toString() ??
                (explicitCat != null && explicitCat.trim().isNotEmpty
                    ? explicitCat
                    : 'LAB_REPORT');
        _processMedicalFileBytes(
          args['fileBytes'] as List<int>,
          args['filename']?.toString() ?? 'report.png',
          resolvedDocType,
          explicitCategory: explicitCat,
          subCategory: args['subCategory']?.toString(),
          petCategory: args['petCategory']?.toString(),
          mimeType: args['mimeType']?.toString(),
          recipientType: args['recipientType']?.toString(),
          petId: args['petId']?.toString(),
          familyMemberId: args['familyMemberId']?.toString(),
          targetPatientName: args['targetPatientName']?.toString(),
        );
      } else {
        setState(() {
          _hasNoDocument = true;
          _pollErrorMessage = 'No document selected. Please capture or select an image.';
        });
      }
    }
  }

  Future<void> _processMedicalFileBytes(
    List<int> bytes,
    String filename,
    String docType, {
    String? explicitCategory,
    String? subCategory,
    String? petCategory,
    String? mimeType,
    String? recipientType,
    String? petId,
    String? familyMemberId,
    String? targetPatientName,
  }) async {
    if (_isProcessing || _extracted) return;
    _retryExtraction = () => _processMedicalFileBytes(
          bytes,
          filename,
          docType,
          explicitCategory: explicitCategory,
          subCategory: subCategory,
          petCategory: petCategory,
          mimeType: mimeType,
          recipientType: recipientType,
          petId: petId,
          familyMemberId: familyMemberId,
          targetPatientName: targetPatientName,
        );
    setState(() {
      _isProcessing = true;
      _pollErrorMessage = null;
      _hasNoDocument = false;
    });

    final upperCat = (explicitCategory ?? '').trim().toUpperCase();
    final upperDoc = docType.trim().toUpperCase();

    final isDental = upperCat == 'DENTAL' ||
        upperCat.startsWith('DENTAL_') ||
        upperDoc.contains('DENTAL');
    final isVision = upperCat == 'VISION' ||
        upperCat.startsWith('VISION_') ||
        upperCat.startsWith('OPHTHAL') ||
        upperCat.startsWith('RETINAL') ||
        upperCat.startsWith('OPTICAL') ||
        upperDoc.contains('VISION') ||
        upperDoc.contains('OPTOMETRY') ||
        upperDoc.contains('RETINAL') ||
        upperDoc.contains('GLASSES') ||
        upperDoc.contains('VISUAL ACUITY');
    final isPet = upperCat == 'PET' ||
        upperCat.startsWith('PET_') ||
        upperCat.contains('VETERINAR') ||
        upperDoc.contains('PET') ||
        upperDoc.contains('VET');
    final isLabReport = !isDental &&
        !isVision &&
        !isPet &&
        (upperCat == 'LAB_REPORT' ||
            upperCat == 'LAB_RESULT' ||
            upperCat == 'LABORATORY' ||
            upperDoc == 'LAB REPORT' ||
            upperDoc.contains('LAB'));
    final isImagingRecord = !isDental &&
        !isVision &&
        !isPet &&
        !isLabReport &&
        (upperCat == 'IMAGING_RECORD' ||
            upperCat == 'IMAGING' ||
            upperCat == 'RADIOLOGY' ||
            upperDoc.contains('IMAGING'));
    final isClinicalReport = !isDental &&
        !isVision &&
        !isPet &&
        !isLabReport &&
        !isImagingRecord &&
        (upperCat == 'CLINICAL_REPORT' ||
            upperCat == 'GENERAL_MEDICAL_REPORT' ||
            upperCat == 'DISCHARGE_SUMMARY' ||
            upperDoc.contains('CLINICAL REPORT'));
    final isClinicalNote = !isDental &&
        !isVision &&
        !isPet &&
        !isLabReport &&
        !isImagingRecord &&
        !isClinicalReport &&
        (upperCat == 'CLINICAL_NOTE' ||
            upperCat == 'CLINICAL' ||
            upperDoc.contains('CLINICAL NOTE') ||
            upperDoc.contains('CLINICAL_NOTE'));

    final resolvedCategory = isVision
        ? 'VISION'
        : (isDental
            ? 'DENTAL'
            : (isPet
                ? 'PET'
                : (isLabReport
                    ? 'LAB_REPORT'
                    : (isImagingRecord
                        ? 'IMAGING_RECORD'
                        : (isClinicalReport
                            ? 'CLINICAL_REPORT'
                            : (isClinicalNote ? 'CLINICAL_NOTE' : 'GENERAL_MEDICAL'))))));

    try {
      final res = isDental
          ? await HealthRecordsService.instance.extractDentalRecordOcr(
              fileBytes: bytes,
              fileName: filename,
              mimeType: mimeType,
              recipientType: recipientType,
              petId: petId,
              familyMemberId: familyMemberId,
              targetPatientName: targetPatientName,
            )
          : (isVision
              ? await HealthRecordsService.instance.extractVisionRecordOcr(
                  fileBytes: bytes,
                  fileName: filename,
                  mimeType: mimeType,
                  recipientType: recipientType,
                  petId: petId,
                  familyMemberId: familyMemberId,
                  targetPatientName: targetPatientName,
                )
              : await HealthRecordsService.instance.extractHealthRecordOcr(
                  fileBytes: bytes,
                  fileName: filename,
                  mimeType: mimeType,
                  recipientType: recipientType,
                  petId: petId,
                  familyMemberId: familyMemberId,
                  targetPatientName: targetPatientName,
                ));

      if (!mounted) return;

      if (res.isSuccess && res.data != null && res.data!.isNotEmpty) {
        final raw = res.data!;
        Map<dynamic, dynamic> data = raw;
        while (data['data'] is Map) {
          data = data['data'] as Map;
        }

        final hasDocumentValues = data.entries.any((entry) {
          if (['title', 'documentType', 'confidence', 'ocrJobId', 'verificationStatus', 'engine'].contains(entry.key)) return false;
          final value = entry.value;
          if (value is String) return value.trim().isNotEmpty && value.trim() != 'Extracted via CareID Gemini AI OCR';
          if (value is List) return value.isNotEmpty;
          if (value is Map) return value.values.any((v) => v != null && v.toString().trim().isNotEmpty);
          return false;
        });
        if (!hasDocumentValues) {
          setState(() {
            _isProcessing = false;
            _pollErrorMessage = 'No readable document fields were extracted. Try a clearer image or enter details manually.';
          });
          return;
        }

        final rawNotes = data['clinicalNotes'] ?? data['summaryText'] ?? data['personalNotes'];
        String formattedNotes = (rawNotes is String && rawNotes.trim().isNotEmpty) ? rawNotes.trim() : '';
        if (isVision) {
          final List<String> visionDetails = [];
          if (data['rightEyeSphere'] != null || data['rightEyeCylinder'] != null || data['rightEyeAxis'] != null) {
            visionDetails.add('OD (Right Eye): SPH ${data['rightEyeSphere'] ?? '-'} | CYL ${data['rightEyeCylinder'] ?? '-'} | AXIS ${data['rightEyeAxis'] ?? '-'}');
          }
          if (data['leftEyeSphere'] != null || data['leftEyeCylinder'] != null || data['leftEyeAxis'] != null) {
            visionDetails.add('OS (Left Eye): SPH ${data['leftEyeSphere'] ?? '-'} | CYL ${data['leftEyeCylinder'] ?? '-'} | AXIS ${data['leftEyeAxis'] ?? '-'}');
          }
          if (data['addPower'] != null) visionDetails.add('ADD: ${data['addPower']}');
          if (data['pupillaryDistance'] != null) visionDetails.add('PD: ${data['pupillaryDistance']}');
          if (data['prism'] != null) visionDetails.add('PRISM: ${data['prism']}');
          if (visionDetails.isNotEmpty) {
            formattedNotes = formattedNotes.isNotEmpty
                ? '${visionDetails.join('\n')}\n\n$formattedNotes'
                : visionDetails.join('\n');
          }
        }

        String? resolvedPetCategory;
        if (isPet) {
          final petToken = (petCategory ?? subCategory ?? docType).trim().toUpperCase();
          if (petToken.contains('VACCIN') || petToken.contains('IMMUNIZ')) {
            resolvedPetCategory = 'VACCINATION';
          } else if (petToken.contains('CLINICAL')) {
            resolvedPetCategory = 'CLINICAL_RECORD';
          } else if (petToken.contains('MEDICAL')) {
            resolvedPetCategory = 'MEDICAL_RECORD';
          }
        }

        final routeArgs = ModalRoute.of(context)?.settings.arguments;
        final routeMap = routeArgs is Map ? Map<String, dynamic>.from(routeArgs) : const <String, dynamic>{};

        final Map<String, dynamic> extractedData = {
          'documentType': data['documentType'] ?? docType,
          'category': resolvedCategory,
          if (subCategory != null && subCategory.trim().isNotEmpty) 'subCategory': subCategory.trim(),
          if (resolvedPetCategory != null) 'petCategory': resolvedPetCategory,
          if (resolvedPetCategory != null) 'recordCategory': resolvedPetCategory,
          if (recipientType != null && recipientType.trim().isNotEmpty)
            'recipientType': recipientType.trim(),
          if (petId != null && petId.trim().isNotEmpty) 'petId': petId.trim(),
          if (familyMemberId != null && familyMemberId.trim().isNotEmpty)
            'familyMemberId': familyMemberId.trim(),
          if (routeMap['memberName'] != null) 'memberName': routeMap['memberName'],
          if (routeMap['relationship'] != null) 'relationship': routeMap['relationship'],
          if (routeMap['photoUrl'] != null) 'photoUrl': routeMap['photoUrl'],
          if (routeMap['lockOwner'] == true) 'lockOwner': true,
          if (routeMap['returnToFamilySharedRecords'] == true)
            'returnToFamilySharedRecords': true,
          'confidence': data['confidence'],
          'engine': raw['engine'] ?? 'Google-Gemini-AI',
          'isSimulated': false,
          'title': data['title'] ??
              (isVision
                  ? 'Vision Prescription'
                  : (isDental
                      ? 'Dental Document'
                      : (isPet ? 'Pet Veterinary Record' : '$docType Report'))),
          'documentDate': data['documentDate'],
          'attendingDoctor': data['prescribingDoctor'] ?? data['attendingDoctor'] ?? data['dentistName'],
          'patientName': data['patientName'],
          'facilityName': data['providerOrFacility'] ?? data['clinicName'] ?? data['clinicOrOptometrist'],
          'documentedDiagnosis': data['documentedDiagnosis'],
          'vitals': data['vitals'],
          'symptoms': data['symptoms'],
          'medications': data['medications'] ?? data['medicines'],
          'laboratoryInvestigations': data['laboratoryInvestigations'] ?? data['results'] ?? data['clinicalMeasurements'],
          'advisedInvestigations': data['advisedInvestigations'],
          'recommendations': data['recommendations'],
          'additionalFields': ocrAdditionalDocumentFields(data),
          'extractedFields': data['extractedFields'],
          'clinicalNotes': formattedNotes.isNotEmpty ? formattedNotes : null,
          'ocrJobId': data['ocrJobId'],
          'fileBytes': bytes,
          'filename': filename,
          'mimeType': mimeType ?? 'image/jpeg',
        };

        setState(() {
          _isProcessing = false;
          _extracted = true;
        });
        Future.delayed(const Duration(milliseconds: 400), () {
          if (mounted) {
            Navigator.of(context).pushReplacementNamed(
              AppRoutes.reviewHealthRecord,
              arguments: extractedData,
            );
          }
        });
      } else {
        setState(() {
          _isProcessing = false;
          _pollErrorMessage = res.errorMessage ?? 'Failed to process document with Gemini AI OCR.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isProcessing = false;
          _pollErrorMessage = 'Failed to process document with Gemini AI OCR: $e';
        });
      }
    }
  }



  Future<void> _submitLiveOcrJobForAttachment(String attachmentId, String docType) async {
    _retryExtraction = () => _submitLiveOcrJobForAttachment(attachmentId, docType);
    setState(() {
      _isProcessing = true;
      _pollErrorMessage = null;
      _hasNoDocument = false;
    });

    try {
      final submitRes = await InsuranceService.instance.submitOcrJob(
        attachmentId: attachmentId,
        documentType: docType,
      );

      if (!mounted) return;

      if (submitRes.isSuccess && submitRes.data is Map) {
        final jobData = submitRes.data as Map;
        final actualData = jobData['data'] is Map ? (jobData['data'] as Map) : jobData;
        final jobId = actualData['id']?.toString();
        if (jobId != null) {
          _jobId = jobId;
          _startRealJobPolling(jobId);
          return;
        }
      }

      setState(() {
        _isProcessing = false;
        _pollErrorMessage = submitRes.errorMessage ?? 'Failed to submit OCR job to live backend.';
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _isProcessing = false;
          _pollErrorMessage = 'Failed to submit OCR job to live backend: $e';
        });
      }
    }
  }

  void _startRealJobPolling(String jobId) {
    int attempts = 0;
    _pollingTimer?.cancel();
    _pollingTimer = Timer.periodic(const Duration(seconds: 2), (t) async {
      attempts++;
      try {
        final res = await InsuranceService.instance.getOcrJob(jobId);
        if (!mounted) {
          t.cancel();
          return;
        }

        if (res.isSuccess && res.data is Map) {
          final jobWrapper = res.data as Map;
          final job = jobWrapper['data'] is Map ? (jobWrapper['data'] as Map) : jobWrapper;
          final status = job['status']?.toString().toUpperCase();

          if (status == 'COMPLETED' || status == 'REVIEW_REQUIRED') {
            t.cancel();
            final jsonRes = await InsuranceService.instance.getOcrJobJson(jobId);
            final fieldsRes = await InsuranceService.instance.getOcrJobFields(jobId);
            final textRes = await InsuranceService.instance.getOcrJobText(jobId);

            final Map<String, dynamic> extractedData = {
              'ocrId': jobId,
              'documentType': job['documentType'] ?? 'LAB_REPORT',
              'confidence': job['overallConfidence'],
              'confidenceLevel': job['confidenceLevel'] ?? 'NORMAL',
              'engine': job['extractionEngine'] ?? 'PP-OCRv4-Mobile-CPU',
              'isSimulated': job['isSimulated'] ?? false,
            };

            if (textRes.isSuccess && textRes.data is Map) {
              final tData = textRes.data as Map;
              final actualText = tData['data'] is Map ? tData['data']['text'] : tData['text'];
              if (actualText != null) extractedData['rawText'] = actualText.toString();
            }

            if (jsonRes.isSuccess && jsonRes.data is Map) {
              final jdata = jsonRes.data as Map;
              final mapData = jdata['data'] is Map ? (jdata['data'] as Map) : jdata;
              if (mapData['fields'] is Map) {
                final fieldsMap = mapData['fields'] as Map;
                fieldsMap.forEach((k, v) {
                  if (v is Map && v['value'] != null) {
                    extractedData[k.toString()] = v['value'];
                  }
                });
              }
            }

            if (fieldsRes.isSuccess) {
              dynamic fData = fieldsRes.data;
              if (fData is Map && fData['data'] is List) fData = fData['data'];
              if (fData is List) {
                for (final item in fData) {
                  if (item is Map && item['fieldName'] != null) {
                    extractedData[item['fieldName'].toString()] = item['fieldValue'];
                  }
                }
              }
            }

            if (mounted) {
              setState(() {
                _isProcessing = false;
                _extracted = true;
              });
              Navigator.of(context).pushReplacementNamed(
                AppRoutes.reviewHealthRecord,
                arguments: extractedData,
              );
            }
            return;
          } else if (status == 'FAILED') {
            t.cancel();
            setState(() {
              _isProcessing = false;
              _pollErrorMessage = job['failureReason']?.toString() ?? 'OCR processing failed on server';
            });
            return;
          }
        }

        if (attempts >= 20) {
          t.cancel();
          setState(() {
            _isProcessing = false;
            _pollErrorMessage = 'OCR processing timed out. Please review details manually.';
          });
        }
      } catch (e) {
        t.cancel();
        if (mounted) {
          setState(() {
            _isProcessing = false;
            _pollErrorMessage = 'OCR polling failed: $e';
          });
        }
      }
    });
  }

  @override
  void dispose() {
    _progressController.dispose();
    _pollingTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FF),
      body: Stack(
        children: [
          // Atmospheric Background Glow Elements (Figma node 20:32323)
          Positioned(
            right: -80,
            top: -80,
            child: Container(
              width: 320,
              height: 320,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    const Color(0xFF75F2FE).withValues(alpha: 0.25),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: -80,
            bottom: 120,
            child: Container(
              width: 320,
              height: 320,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    const Color(0xFF3F1D8B).withValues(alpha: 0.12),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),

          // Main Scrollable / Centered Content Canvas
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(
                  top: 72,
                  bottom: 24,
                  left: 20,
                  right: 20,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (_hasNoDocument)
                      _buildNoDocumentView()
                    else ...[
                      // Scanning Visual Bento Section (Figma node 20:32349)
                      _buildScanningVisualCard(),

                      const SizedBox(height: 24),

                      // 4-Segment Step Indicator Progress Bar (Figma node 20:32377)
                      _buildStepIndicators(),

                      const SizedBox(height: 24),

                      // Status Text Area (Figma node 20:32328)
                      Text(
                        _pollErrorMessage != null
                            ? 'Processing Error'
                            : 'Extracting Report Information...',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: _pollErrorMessage != null ? const Color(0xFFEF4444) : const Color(0xFF28006D),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _pollErrorMessage ??
                            'Our secure vault is processing your data with clinical precision. Please wait a moment.',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: FontWeight.w400,
                          color: _pollErrorMessage != null ? const Color(0xFFB91C1C) : const Color(0xFF494552),
                          height: 1.45,
                        ),
                      ),

                      if (_pollErrorMessage != null) ...[
                        const SizedBox(height: 16),
                        if (_retryExtraction != null)
                          ElevatedButton(
                            onPressed: _isProcessing ? null : () => _retryExtraction!(),
                            child: Text(_isProcessing ? 'Retrying...' : 'Retry OCR'),
                          ),
                        if (ModalRoute.of(context)?.settings.arguments is Map && (ModalRoute.of(context)?.settings.arguments as Map)['fileBytes'] is List<int>)
                          TextButton(onPressed: () async {
                            final args = ModalRoute.of(context)!.settings.arguments as Map;
                            final title = await showDialog<String>(context: context, builder: (dialogContext) {
                              String value = '';
                              return AlertDialog(title: const Text('Enter document title'), content: TextField(onChanged: (text) => value = text), actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')), TextButton(onPressed: () { if (value.trim().isNotEmpty) Navigator.pop(dialogContext, value.trim()); }, child: const Text('Continue'))]);
                            });
                            if (!mounted || title == null) return;
                            Navigator.of(context).pushReplacementNamed(AppRoutes.chooseRecordCategory, arguments: <String, dynamic>{...Map<String, dynamic>.from(args), 'title': title, 'ocrJobId': null, 'confidence': null, 'manualEntry': true});
                          }, child: const Text('Enter details manually')),
                        ElevatedButton.icon(
                          onPressed: () {
                            Navigator.of(context).pushReplacementNamed(AppRoutes.scanReports);
                          },
                          icon: const Icon(Icons.refresh, color: Colors.white, size: 18),
                          label: Text(
                            'Capture Again',
                            style: GoogleFonts.plusJakartaSans(
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF28006D),
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ],

                      const SizedBox(height: 28),

                      // Detail Cards: Security & Storage (Figma node 20:32334)
                      _buildDetailCards(),
                    ],
                  ],
                ),
              ),
            ),
          ),

          // Fixed Top App Bar (Figma node 20:32383)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: _buildTopAppBar(),
          ),
        ],
      ),

      // Docked unified Bottom Navigation Bar (Tab 1: Records active)
      bottomNavigationBar: const CareIDBottomNavBar(
        currentIndex: 1,
      ),
    );
  }

  /// Top App Bar (Figma node 20:32383)
  Widget _buildTopAppBar() {
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          height: 64 + MediaQuery.of(context).padding.top,
          padding: EdgeInsets.only(
            top: MediaQuery.of(context).padding.top,
            left: 16,
            right: 16,
          ),
          decoration: BoxDecoration(
            color: const Color(0xFFF8F9FF).withValues(alpha: 0.90),
            border: Border(
              bottom: BorderSide(
                color: const Color(0xFFCBC4D4).withValues(alpha: 0.25),
                width: 1.0,
              ),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Left: Back button + Title + Badge
              Expanded(
                child: Row(
                  children: [
                    GestureDetector(
                      key: const Key('ocr_processing_back_button'),
                      onTap: () => Navigator.of(context).pop(),
                      behavior: HitTestBehavior.opaque,
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: const BoxDecoration(
                          color: Colors.transparent,
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: SvgPicture.asset(
                            'assets/icons/qr_preview_back.svg',
                            width: 16,
                            height: 16,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'OCR Processing',
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF28006D),
                          letterSpacing: -0.2,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Image.asset(
                      'assets/images/card_id_badge.png',
                      height: 20,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => const SizedBox(),
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 36),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNoDocumentView() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE8DDFF)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F000000),
            blurRadius: 16,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          const Icon(
            Icons.document_scanner_outlined,
            size: 56,
            color: Color(0xFF28006D),
          ),
          const SizedBox(height: 16),
          Text(
            'No Document Selected',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF28006D),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'No medical report was selected or captured. Please take a photo of your medical report or select one from your gallery to process with the live OCR engine.',
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 14,
              color: const Color(0xFF494552),
              height: 1.4,
            ),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.of(context).pushReplacementNamed(AppRoutes.scanReports);
            },
            icon: const Icon(Icons.camera_alt, color: Colors.white, size: 20),
            label: Text(
              'Capture Medical Report',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF28006D),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Scanning Visual Section (Bento Card Layout, Figma node 20:32349)
  Widget _buildScanningVisualCard() {
    return AspectRatio(
      aspectRatio: 1.5,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.60),
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1428006D),
              blurRadius: 32,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Stack(
            children: [
              // Blurred Document Skeleton Placeholder
              Padding(
                padding: const EdgeInsets.all(20),
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF4FF),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: const Color(0xFFCBC4D4),
                      style: BorderStyle.solid,
                    ),
                  ),
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: const BoxDecoration(
                              color: Color(0xFFDCE9FF),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  height: 12,
                                  width: 140,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFCBC4D4).withValues(alpha: 0.5),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Container(
                                  height: 10,
                                  width: 90,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFCBC4D4).withValues(alpha: 0.35),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: Container(
                              height: 12,
                              decoration: BoxDecoration(
                                color: const Color(0xFFCBC4D4).withValues(alpha: 0.3),
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Container(
                              height: 12,
                              decoration: BoxDecoration(
                                color: const Color(0xFFCBC4D4).withValues(alpha: 0.3),
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              // Scanning Line Overlay
              AnimatedBuilder(
                animation: _progressAnimation,
                builder: (context, child) {
                  return Align(
                    alignment: Alignment(0, (_progressAnimation.value * 2) - 1.0),
                    child: Container(
                      height: 4,
                      width: double.infinity,
                      decoration: const BoxDecoration(
                        color: Color(0xFF006971),
                        boxShadow: [
                          BoxShadow(
                            color: Color(0xFF006971),
                            blurRadius: 15,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),

              // Centered Shield Progress Ring (Figma node 20:32365)
              Center(
                child: AnimatedBuilder(
                  animation: _progressAnimation,
                  builder: (context, child) {

                    return Container(
                      width: 110,
                      height: 110,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.90),
                        border: Border.all(
                          color: const Color(0xFF006971),
                          width: 3,
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x1F28006D),
                            blurRadius: 15,
                            offset: Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            _extracted ? '100%' : (_pollErrorMessage != null ? '—' : '…'),
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF28006D),
                            ),
                          ),
                          Text(
                            _extracted ? 'EXTRACTED' : (_pollErrorMessage != null ? 'FAILED' : 'PROCESSING'),
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.2,
                              color: const Color(0xFF006971),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 4-Segment Step Indicator Progress Bar (Figma node 20:32377)
  Widget _buildStepIndicators() {
    return AnimatedBuilder(
      animation: _progressAnimation,
      builder: (context, child) {
        final progress = _extracted ? 1.0 : (_pollErrorMessage != null ? 0.0 : 0.25);

        return Row(
          children: List.generate(4, (i) {
            final isFilled = progress >= ((i + 1) * 0.25);
            final isCurrent = !isFilled && (progress >= (i * 0.25));

            return Expanded(
              child: Container(
                margin: EdgeInsets.only(
                  left: i == 0 ? 0 : 4,
                  right: i == 3 ? 0 : 4,
                ),
                height: 6,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(9999),
                  color: isFilled
                      ? const Color(0xFF28006D)
                      : (isCurrent ? const Color(0xFF006971) : const Color(0xFFDCE9FF)),
                ),
              ),
            );
          }),
        );
      },
    );
  }

  /// Detail Cards: Security & Storage (Figma node 20:32334)
  Widget _buildDetailCards() {
    return Row(
      children: [
        // Security Card
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white.withValues(alpha: 0.60)),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x0D000000),
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.shield_outlined,
                  size: 20,
                  color: Color(0xFF006971),
                ),
                const SizedBox(height: 8),
                Text(
                  'SECURITY',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: const Color(0xFF7A7583),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'AES-256 Encrypted',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
              ],
            ),
          ),
        ),

        const SizedBox(width: 12),

        // Storage Card
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF006971).withValues(alpha: 0.20)),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x0D000000),
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.cloud_done_outlined,
                  size: 20,
                  color: Color(0xFF006971),
                ),
                const SizedBox(height: 8),
                Text(
                  'STORAGE',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: const Color(0xFF7A7583),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Cloud Sync Active',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

