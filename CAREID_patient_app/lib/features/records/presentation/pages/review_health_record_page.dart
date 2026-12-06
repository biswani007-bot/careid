import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:care_id_patient_app/core/routing/app_routes.dart';
import 'package:care_id_patient_app/core/theme/app_colors.dart';
import '../../data/health_records_service.dart';
import '../../../../core/state/app_data_sync_manager.dart';
import '../widgets/structured_clinical_notes_view.dart';

/// 100% Document-Driven Clinical Record Review
/// Strictly renders only information extracted from the source document by Gemini AI.
/// Zero hardcoded vitals, zero fake symptoms, zero stock photos, zero invented diagnoses.
class ReviewHealthRecordPage extends StatefulWidget {
  final Map<String, dynamic>? initialData;

  const ReviewHealthRecordPage({super.key, this.initialData});

  @override
  State<ReviewHealthRecordPage> createState() => _ReviewHealthRecordPageState();
}

class _ReviewHealthRecordPageState extends State<ReviewHealthRecordPage> {
  Map<String, dynamic>? _extractedData;
  bool _isSaving = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_extractedData == null) {
      if (widget.initialData != null) {
        _extractedData = Map<String, dynamic>.from(widget.initialData!);
      } else {
        final args = ModalRoute.of(context)?.settings.arguments;
        if (args is Map<String, dynamic>) {
          _extractedData = Map<String, dynamic>.from(args);
        }
      }
    }
  }

  void _onProceedToCategorySelection() {
    if (_extractedData == null) return;
    Navigator.of(context).pushNamed(
      AppRoutes.chooseRecordCategory,
      arguments: _extractedData,
    );
  }

  String _formatReadableLabel(String raw) {
    final spaced = raw
        .replaceAllMapped(RegExp(r'([a-z])([A-Z])'), (m) => '${m.group(1)} ${m.group(2)}')
        .replaceAll('_', ' ')
        .replaceAll('-', ' ')
        .trim();
    if (spaced.isEmpty) return raw;
    return spaced
        .split(RegExp(r'\s+'))
        .map((w) => w.isEmpty ? '' : '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }

  Future<void> _editExtractedDetails() async {
    final data = _extractedData;
    if (data == null) return;
    const fields = {
      'title': 'Document title',
      'documentDate': 'Document date (YYYY-MM-DD)',
      'patientName': 'Patient name on document',
      'attendingDoctor': 'Doctor name',
      'facilityName': 'Hospital or clinic',
      'documentedDiagnosis': 'Documented diagnosis',
      'clinicalNotes': 'Clinical notes',
    };
    final controllers = fields.map((key, _) => MapEntry(key, TextEditingController(
      text: (data[key] ?? (key == 'clinicalNotes' ? data['summaryText'] : null))?.toString() ?? '',
    )));
    final rowControllers = <String, List<Map<String, TextEditingController>>>{};
    for (final section in ['medications', 'laboratoryInvestigations', 'additionalFields']) {
      final rows = data[section];
      if (rows is! List) continue;
      rowControllers[section] = rows.whereType<Map>().map((row) => <String, TextEditingController>{
        for (final field in row.entries)
          if (field.value is String || field.value is num)
            field.key.toString(): TextEditingController(text: field.value.toString()),
      }).toList();
    }
    try {
      final navigator = Navigator.of(context, rootNavigator: true);
      final route = DialogRoute<Map<String, dynamic>>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Review and edit document details'),
          content: SingleChildScrollView(child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [...fields.entries.map((field) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: TextField(controller: controllers[field.key], decoration: InputDecoration(labelText: field.value), maxLines: field.key == 'clinicalNotes' ? 3 : 1),
            )), for (final section in rowControllers.entries) ...[
              Text(_formatReadableLabel(section.key)),
              for (final row in section.value) ...[
                for (final field in row.entries) TextField(controller: field.value, decoration: InputDecoration(labelText: _formatReadableLabel(field.key))),
                const Divider(),
              ],
            ]],
          )),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.pop(dialogContext, <String, dynamic>{for (final entry in controllers.entries) entry.key: entry.value.text.trim()}), child: const Text('Apply edits')),
          ],
        ),
      );
      final edited = await navigator.push(route);
      // Popping a dialog resolves its result before its reverse animation and
      // subtree are disposed. Keep text controllers alive until route removal.
      await route.completed;
      if (mounted && edited != null) {
        for (final section in rowControllers.entries) {
          final original = (data[section.key] as List).whereType<Map>().toList();
          edited[section.key] = [for (var i = 0; i < section.value.length; i++) {...original[i], ...section.value[i].map((key, controller) => MapEntry(key, controller.text.trim()))}];
        }
        setState(() => _extractedData = {...data, ...edited});
      }
    } finally {
      for (final controller in controllers.values) { controller.dispose(); }
      for (final section in rowControllers.values) {
        for (final row in section) { for (final controller in row.values) { controller.dispose(); } }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _extractedData ?? {};
    final title = data['title']?.toString() ?? 'Medical Document Review';
    final docType = data['documentType']?.toString() ?? 'Medical Report';
    final docDate = data['documentDate']?.toString();
    final doctor = data['attendingDoctor']?.toString();
    final facility = data['facilityName']?.toString();
    final diagnosis = data['documentedDiagnosis']?.toString();
    final vitals = data['vitals'] is Map ? data['vitals'] as Map : null;
    final symptoms = data['symptoms'] is List ? List.from(data['symptoms'] as List) : <dynamic>[];
    final medications = data['medications'] is List
        ? List.from(data['medications'] as List)
        : (data['medicines'] is List ? List.from(data['medicines'] as List) : <dynamic>[]);
    final labs = data['laboratoryInvestigations'] is List
        ? List.from(data['laboratoryInvestigations'] as List)
        : (data['results'] is List ? List.from(data['results'] as List) : <dynamic>[]);
    final advisedTests = data['advisedInvestigations'] is List ? List.from(data['advisedInvestigations'] as List) : <dynamic>[];
    final recommendations = data['recommendations'] is List ? List.from(data['recommendations'] as List) : <dynamic>[];
    final clinicalNotes = (data['clinicalNotes'] ?? data['summaryText'])?.toString();
    final List<Map<String, String>> additionalFields = [];
    if (data['additionalFields'] is List) {
      for (final item in (data['additionalFields'] as List)) {
        if (item is Map && item['label'] != null && item['value'] != null) {
          final val = item['value'].toString().trim();
          if (val.isNotEmpty) {
            additionalFields.add({'label': _formatReadableLabel(item['label'].toString()), 'value': val});
          }
        }
      }
    } else if (data['extractedFields'] is Map) {
      (data['extractedFields'] as Map).forEach((k, v) {
        final val = v?.toString().trim() ?? '';
        if (val.isNotEmpty) {
          additionalFields.add({'label': _formatReadableLabel(k.toString()), 'value': val});
        }
      });
    }
    final fileBytes = data['fileBytes'] as Uint8List?;
    final filename = data['filename']?.toString() ?? 'Scanned Document';

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: Text(
          'Review Clinical Record',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF0F172A),
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Color(0xFF0F172A)),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 16, top: 12, bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFDCFCE7),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.verified, size: 14, color: Color(0xFF16A34A)),
                const SizedBox(width: 4),
                Text(
                  'DOCUMENT DRIVEN',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF16A34A),
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header Card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF0284C7), Color(0xFF0369A1)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF0284C7).withOpacity(0.2),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        docType.toUpperCase(),
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          letterSpacing: 1.0,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      title,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    if (facility != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        facility,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: Colors.white.withOpacity(0.9),
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        if (doctor != null) ...[
                          const Icon(Icons.person_outline, size: 14, color: Colors.white70),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              doctor,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13,
                                color: Colors.white.withOpacity(0.9),
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                        if (docDate != null) ...[
                          const Icon(Icons.calendar_today_outlined, size: 14, color: Colors.white70),
                          const SizedBox(width: 4),
                          Text(
                            docDate,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 13,
                              color: Colors.white.withOpacity(0.9),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // Documented Diagnosis Section (Strictly if present on document)
              if (diagnosis != null && diagnosis.isNotEmpty) ...[
                _buildSectionCard(
                  title: 'DOCUMENTED DIAGNOSIS',
                  icon: Icons.assignment_outlined,
                  color: const Color(0xFF0F766E),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0FDFA),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFCCFBF1)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.check_circle_outline, color: Color(0xFF0D9488), size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            diagnosis,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF115E59),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // Vitals Section (ONLY if explicitly written on document)
              if (vitals != null &&
                  (vitals['bloodPressure'] != null ||
                      vitals['heartRate'] != null ||
                      vitals['temperature'] != null ||
                      vitals['respiratoryRate'] != null ||
                      vitals['oxygenSaturation'] != null)) ...[
                _buildSectionCard(
                  title: 'DOCUMENTED VITALS',
                  icon: Icons.monitor_heart_outlined,
                  color: const Color(0xFFE11D48),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      if (vitals['bloodPressure'] != null)
                        _buildVitalBadge('BLOOD PRESSURE', vitals['bloodPressure'].toString(), 'mmHg', Icons.favorite),
                      if (vitals['heartRate'] != null)
                        _buildVitalBadge('HEART RATE', vitals['heartRate'].toString(), 'BPM', Icons.speed),
                      if (vitals['temperature'] != null)
                        _buildVitalBadge('TEMPERATURE', vitals['temperature'].toString(), '°C', Icons.thermostat),
                      if (vitals['respiratoryRate'] != null)
                        _buildVitalBadge('RESPIRATORY RATE', vitals['respiratoryRate'].toString(), '/min', Icons.air),
                      if (vitals['oxygenSaturation'] != null)
                        _buildVitalBadge('O2 SATURATION', vitals['oxygenSaturation'].toString(), '%', Icons.water_drop),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // Laboratory Investigations Section (Values & Units)
              if (labs.isNotEmpty) ...[
                _buildSectionCard(
                  title: 'LABORATORY INVESTIGATIONS',
                  icon: Icons.biotech_outlined,
                  color: const Color(0xFF7C3AED),
                  child: Column(
                    children: labs.map((l) {
                      final item = l is Map ? l : <String, dynamic>{};
                      final testName = item['test']?.toString() ?? 'Test';
                      final value = item['value']?.toString() ?? '-';
                      final unit = item['unit']?.toString() ?? '';
                      final ref = item['referenceRange']?.toString();

                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              flex: 6,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    testName,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: const Color(0xFF1E293B),
                                    ),
                                  ),
                                  if (item['abnormalFlag']?.toString().trim().isNotEmpty == true)
                                    Text('Reported flag: ${item['abnormalFlag']}'),
                                  if (ref != null && ref.isNotEmpty)
                                    Text(
                                      'Ref: $ref',
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 11,
                                        color: const Color(0xFF64748B),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEDE9FE),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '$value $unit'.trim(),
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: const Color(0xFF6D28D9),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // Prescribed Medications Section
              if (medications.isNotEmpty) ...[
                _buildSectionCard(
                  title: 'PRESCRIBED MEDICINES',
                  icon: Icons.medication_outlined,
                  color: const Color(0xFF2563EB),
                  child: Column(
                    children: medications.map((m) {
                      final med = m is Map ? m : <String, dynamic>{};
                      final medName = med['name']?.toString() ?? 'Medicine';
                      final strength = med['strength']?.toString();
                      final freq = med['frequency']?.toString();
                      final duration = med['duration']?.toString();
                      final instructions = med['instructions']?.toString();
                      final isUncertain = med['isUncertain'] == true;

                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isUncertain ? const Color(0xFFF59E0B) : const Color(0xFFE2E8F0),
                            width: isUncertain ? 1.5 : 1.0,
                          ),
                          boxShadow: const [
                            BoxShadow(color: Color(0x06000000), blurRadius: 4, offset: Offset(0, 1)),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    strength != null ? '$medName ($strength)' : medName,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: const Color(0xFF0F172A),
                                    ),
                                  ),
                                ),
                                if (freq != null && freq.isNotEmpty)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFEFF6FF),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      freq,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: const Color(0xFF2563EB),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            if (duration != null && duration.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                'Duration: $duration',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 12,
                                  color: const Color(0xFF64748B),
                                ),
                              ),
                            ],
                            for (final key in ['dose', 'route', 'quantity', 'refills', 'dosageForm'])
                              if (med[key] != null && med[key].toString().trim().isNotEmpty)
                                Text('${_formatReadableLabel(key)}: ${med[key]}'),
                            if (instructions != null && instructions.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                'Instructions: $instructions',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: const Color(0xFF334155),
                                ),
                              ),
                            ],
                            if (isUncertain) ...[
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFEF3C7),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.warning_amber_rounded, size: 14, color: Color(0xFFD97706)),
                                    const SizedBox(width: 6),
                                    Text(
                                      'Needs verification against original document',
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: const Color(0xFFB45309),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // Advised Investigations & Tests
              if (advisedTests.isNotEmpty) ...[
                _buildSectionCard(
                  title: 'ADVISED INVESTIGATIONS',
                  icon: Icons.science_outlined,
                  color: const Color(0xFF0284C7),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: advisedTests.map((t) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            const Icon(Icons.arrow_right, color: Color(0xFF0284C7), size: 20),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                t.toString(),
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 14,
                                  color: const Color(0xFF334155),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // Clinical Notes Section
              if (clinicalNotes != null && clinicalNotes.trim().isNotEmpty) ...[
                _buildSectionCard(
                  title: 'CLINICAL NOTES',
                  icon: Icons.notes_outlined,
                  color: const Color(0xFF0F766E),
                  child: StructuredClinicalNotesView(
                    rawText: clinicalNotes.trim(),
                    plainTextStyle: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      height: 1.5,
                      color: const Color(0xFF334155),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // Recommendations Section
              if (recommendations.isNotEmpty) ...[
                _buildSectionCard(
                  title: 'RECOMMENDATIONS & FOLLOW-UP',
                  icon: Icons.recommend_outlined,
                  color: const Color(0xFF7C3AED),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: recommendations.map((r) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.check_circle_outline, color: Color(0xFF7C3AED), size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                r.toString(),
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 14,
                                  color: const Color(0xFF334155),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // Dynamic Additional Extracted Fields
              if (additionalFields.isNotEmpty) ...[
                _buildSectionCard(
                  title: 'ADDITIONAL EXTRACTED DETAILS',
                  icon: Icons.list_alt_outlined,
                  color: const Color(0xFF334155),
                  child: Column(
                    children: additionalFields.map((field) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 2,
                              child: Text(
                                field['label'] ?? '',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF64748B),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              flex: 3,
                              child: Text(
                                field['value'] ?? '',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: const Color(0xFF0F172A),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // Original Captured Document (Actual Image)
              _buildSectionCard(
                title: 'ORIGINAL CAPTURED DOCUMENT',
                icon: Icons.image_outlined,
                color: const Color(0xFF475569),
                child: fileBytes != null && fileBytes.isNotEmpty
                    ? Container(
                        height: 220,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFCBD5E1)),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Image.memory(
                              fileBytes,
                              fit: BoxFit.cover,
                            ),
                            Positioned(
                              bottom: 10,
                              right: 10,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(
                                  color: Colors.black.withOpacity(0.7),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  filename,
                                  style: GoogleFonts.plusJakartaSans(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    : Container(
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Center(
                          child: Text(
                            'Original document preview unavailable',
                            style: GoogleFonts.plusJakartaSans(
                              color: const Color(0xFF64748B),
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ),
              ),

              const SizedBox(height: 32),
              if (data['patientName']?.toString().trim().isNotEmpty == true)
                Text('Patient name on document: ${data['patientName']}'),
              OutlinedButton.icon(
                onPressed: _editExtractedDetails,
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Edit extracted details'),
              ),

              // Bottom Proceed Button
              ElevatedButton.icon(
                onPressed: _onProceedToCategorySelection,
                icon: const Icon(Icons.arrow_forward, size: 20),
                label: Text(
                  'Choose Record Category & Save',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0284C7),
                  foregroundColor: Colors.white,
                  minimumSize: const Size(double.infinity, 54),
                  elevation: 2,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionCard({
    required String title,
    required IconData icon,
    required Color color,
    required Widget child,
  }) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFF1F5F9)),
        boxShadow: const [
          BoxShadow(color: Color(0x06000000), blurRadius: 4, offset: Offset(0, 1)),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 8),
              Text(
                title,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.0,
                  color: color,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _buildVitalBadge(String label, String value, String unit, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF1F2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFFE4E6)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: const Color(0xFFE11D48)),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFFBE123C),
                ),
              ),
              Text(
                '$value $unit'.trim(),
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF881337),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
