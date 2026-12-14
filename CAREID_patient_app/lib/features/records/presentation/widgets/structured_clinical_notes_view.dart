import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Renders clinical notes / observations and OCR-extracted document data cleanly.
/// Never displays raw JSON or technical OCR metadata keys in the UI.
class StructuredClinicalNotesView extends StatelessWidget {
  final String rawText;
  final TextStyle? plainTextStyle;

  const StructuredClinicalNotesView({
    super.key,
    required this.rawText,
    this.plainTextStyle,
  });

  static const Set<String> _technicalKeys = {
    'schemaversion',
    'source',
    'verifiedbyclinician',
    'ocrjobid',
    'attachmentid',
    'extractionengine',
    'confidence',
    'overallconfidence',
    'confidencelevel',
    'isidentitymismatch',
    'targetprofileid',
    'targetpatientname',
    'documentsubjectname',
    'autoapprovalblockedreason',
    'medicationscount',
    'labscount',
    'fieldscount',
    '_malformedocr',
  };

  static String _normalizeKey(String key) =>
      key.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  /// Returns true when [rawText] is OCR-derived structured data rather than
  /// genuine physician-authored observations.
  static bool isOcrDerivedContent(String? rawText) {
    if (rawText == null) return false;
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) return false;
    if (trimmed.startsWith('{') || trimmed.startsWith('[')) return true;
    if (trimmed.startsWith('"') && trimmed.contains('{')) return true;
    if (trimmed.contains('Extracted Fields:') ||
        trimmed.contains('Document field:') ||
        trimmed.contains('Documented medicine:') ||
        trimmed.contains('Documented lab result:') ||
        trimmed.contains('PATIENT_OCR_CONFIRMED') ||
        trimmed.contains('medicationsCount') ||
        RegExp(r'medication_\d+\s*:', caseSensitive: false).hasMatch(trimmed)) {
      return true;
    }
    return false;
  }

  static Map<String, dynamic>? tryParseJsonMap(String? text) {
    if (text == null) return null;
    var candidate = text.trim();
    if (candidate.isEmpty) return null;

    // Handle double-encoded JSON string
    if (candidate.startsWith('"') && candidate.endsWith('"')) {
      try {
        final inner = jsonDecode(candidate);
        if (inner is String) {
          candidate = inner.trim();
        } else if (inner is Map) {
          return Map<String, dynamic>.from(inner);
        }
      } catch (_) {
        return null;
      }
    }

    if (!candidate.startsWith('{')) return null;
    try {
      final decoded = jsonDecode(candidate);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {
      // Malformed JSON: return sentinel so raw JSON is never shown
      return {'_malformedOcr': true};
    }
    return {'_malformedOcr': true};
  }

  static String formatLabel(String key) {
    final spaced = key
        .replaceAllMapped(RegExp(r'([a-z])([A-Z])'), (m) => '${m[1]} ${m[2]}')
        .replaceAll('_', ' ')
        .replaceAll('-', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (spaced.isEmpty) return key;
    return spaced[0].toUpperCase() + spaced.substring(1);
  }

  static Map<String, dynamic>? tryParseLegacyOcrText(String? text) {
    if (text == null) return null;
    final trimmed = text.trim();
    final isExtractedBlock =
        trimmed.contains('Extracted Fields:') ||
        RegExp(r'medication_\d+\s*:', caseSensitive: false).hasMatch(trimmed);
    final isLegacyDocText =
        trimmed.contains('Document field:') ||
        trimmed.contains('Documented medicine:') ||
        trimmed.contains('Documented lab result:');
    if (!isExtractedBlock && !isLegacyDocText) {
      return null;
    }

    final meds = <Map<String, dynamic>>[];
    final labs = <Map<String, dynamic>>[];
    final additional = <Map<String, dynamic>>[];
    final rootFields = <String, dynamic>{};
    String? notes;

    Map<String, dynamic> parsePairs(String body) {
      final map = <String, dynamic>{};
      for (final part in body.split(';')) {
        final idx = part.indexOf(':');
        if (idx <= 0) continue;
        final k = part.substring(0, idx).trim();
        final v = part.substring(idx + 1).trim();
        if (k.isNotEmpty && v.isNotEmpty) map[k] = v;
      }
      return map;
    }

    for (final rawLine in trimmed.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty || line == 'Extracted Fields:') continue;

      if (line.startsWith('Documented medicine:')) {
        final parsed = parsePairs(line.substring('Documented medicine:'.length));
        if (parsed.isNotEmpty) meds.add(parsed);
      } else if (line.startsWith('Documented lab result:')) {
        final parsed = parsePairs(line.substring('Documented lab result:'.length));
        if (parsed.isNotEmpty) labs.add(parsed);
      } else if (line.startsWith('Document field:')) {
        final parsed = parsePairs(line.substring('Document field:'.length));
        if (parsed['label'] != null && parsed['value'] != null) {
          additional.add({'label': parsed['label'], 'value': parsed['value']});
        } else if (parsed.isNotEmpty) {
          additional.addAll(
            parsed.entries.map((e) => {'label': e.key, 'value': e.value}),
          );
        }
      } else if (line.startsWith('Clinical notes:')) {
        notes = line.substring('Clinical notes:'.length).trim();
      } else if (line.startsWith('Document patient name:')) {
        additional.add({
          'label': 'Document patient name',
          'value': line.substring('Document patient name:'.length).trim(),
        });
      } else {
        final colonIdx = line.indexOf(':');
        if (colonIdx > 0) {
          final rawKey = line.substring(0, colonIdx).trim();
          final rawVal = line.substring(colonIdx + 1).trim();
          final norm = _normalizeKey(rawKey);
          if (_technicalKeys.contains(norm) || rawVal.isEmpty) continue;

          if (RegExp(r'^medication_?\d*$', caseSensitive: false).hasMatch(rawKey)) {
            final medObj = tryParseJsonMap(rawVal);
            if (medObj != null && !medObj.containsKey('_malformedOcr')) {
              meds.add(medObj);
              continue;
            }
          }
          if (rawVal.startsWith('{')) {
            final nested = tryParseJsonMap(rawVal);
            if (nested != null && !nested.containsKey('_malformedOcr')) {
              if (nested.containsKey('name') || nested.containsKey('drugName')) {
                meds.add(nested);
                continue;
              }
            }
          }
          rootFields[rawKey] = rawVal;
        }
      }
    }

    if (meds.isEmpty &&
        labs.isEmpty &&
        additional.isEmpty &&
        rootFields.isEmpty &&
        (notes == null || notes.isEmpty)) {
      return null;
    }

    return {
      'source': 'PATIENT_OCR_CONFIRMED',
      'verifiedByClinician': false,
      ...rootFields,
      if (meds.isNotEmpty) 'medications': meds,
      if (labs.isNotEmpty) 'laboratoryInvestigations': labs,
      if (notes != null && notes.isNotEmpty) 'clinicalNotes': notes,
      if (additional.isNotEmpty) 'additionalFields': additional,
    };
  }

  @override
  Widget build(BuildContext context) {
    final trimmedRaw = rawText.trim();
    if (trimmedRaw.isEmpty) {
      return _mutedMessage('No clinical details recorded.');
    }

    final parsed = tryParseJsonMap(trimmedRaw) ?? tryParseLegacyOcrText(trimmedRaw);
    if (parsed == null) {
      final cleanedPlain =
          trimmedRaw.replaceAll(RegExp(r'\[OCR-VERIFIED:[^\]]+\]'), '').trim();
      return Text(
        cleanedPlain.isNotEmpty ? cleanedPlain : trimmedRaw,
        style: plainTextStyle ??
            GoogleFonts.plusJakartaSans(
              fontSize: 14,
              height: 1.5,
              color: const Color(0xFF334155),
            ),
      );
    }

    if (parsed['_malformedOcr'] == true) {
      return _mutedMessage(
        'Extracted document details could not be formatted. Please view the original attached document.',
      );
    }

    final isUnverifiedOcr =
        parsed['verifiedByClinician'] == false ||
        parsed['source'] == 'PATIENT_OCR_CONFIRMED';

    final medications = <dynamic>[
      ..._asList(parsed['medications'] ?? parsed['medicines']),
    ];
    final labs = _asList(
      parsed['laboratoryInvestigations'] ??
          parsed['results'] ??
          parsed['clinicalMeasurements'],
    );
    final recommendations = _asList(parsed['recommendations']);
    final advised = _asList(parsed['advisedInvestigations']);
    final allRecommendations = [...recommendations, ...advised];

    final notesText = (parsed['clinicalNotes'] ??
            parsed['summaryText'] ??
            parsed['personalNotes'] ??
            parsed['observations'] ??
            parsed['summary'])
        ?.toString()
        .trim();

    String? firstString(List<String> keys) {
      for (final k in keys) {
        final v = parsed[k];
        if (v != null && v.toString().trim().isNotEmpty) {
          return v.toString().trim();
        }
      }
      if (parsed['extractedFields'] is Map) {
        final ef = parsed['extractedFields'] as Map;
        for (final k in keys) {
          final v = ef[k];
          if (v != null && v.toString().trim().isNotEmpty) {
            return v.toString().trim();
          }
        }
      }
      return null;
    }

    final documentType = firstString(['documentType', 'reportType']);
    final facility = firstString(['providerOrFacility', 'facilityName', 'clinicName']);
    final documentTitle = firstString(['title']);
    final prescribingDoctor = firstString(['prescribingDoctor', 'attendingDoctor', 'doctorName', 'dentistName']);
    final documentDate = firstString(['documentDate']);

    final summaryEntries = <MapEntry<String, String>>[];
    if (documentType != null) summaryEntries.add(MapEntry('Document Type', documentType));
    if (facility != null) summaryEntries.add(MapEntry('Facility / Provider', facility));
    if (documentTitle != null && documentTitle != documentType) {
      summaryEntries.add(MapEntry('Document Title', documentTitle));
    }
    if (prescribingDoctor != null) summaryEntries.add(MapEntry('Prescribing Doctor', prescribingDoctor));
    if (documentDate != null) summaryEntries.add(MapEntry('Document Date', documentDate));

    final additionalEntries = <MapEntry<String, String>>[];
    const handledNormalized = {
      'medications',
      'medicines',
      'laboratoryinvestigations',
      'results',
      'clinicalmeasurements',
      'recommendations',
      'advisedinvestigations',
      'clinicalnotes',
      'summarytext',
      'personalnotes',
      'observations',
      'summary',
      'extractedfields',
      'additionalfields',
      'documenttype',
      'reporttype',
      'providerorfacility',
      'facilityname',
      'clinicname',
      'title',
      'prescribingdoctor',
      'attendingdoctor',
      'doctorname',
      'dentistname',
      'documentdate',
    };

    void handleDynamicField(String rawKey, dynamic rawVal) {
      final norm = _normalizeKey(rawKey);
      if (_technicalKeys.contains(norm) || handledNormalized.contains(norm)) {
        return;
      }
      if (RegExp(r'^medication_?\d+$', caseSensitive: false).hasMatch(rawKey)) {
        if (rawVal is Map) {
          medications.add(rawVal);
          return;
        }
        if (rawVal is String) {
          final decoded = tryParseJsonMap(rawVal);
          if (decoded != null && !decoded.containsKey('_malformedOcr')) {
            medications.add(decoded);
            return;
          }
        }
      }
      final val = _stringifyValue(rawVal);
      if (val.isNotEmpty) {
        additionalEntries.add(MapEntry(formatLabel(rawKey), val));
      }
    }

    if (parsed['additionalFields'] is List) {
      for (final item in (parsed['additionalFields'] as List)) {
        if (item is Map && item['label'] != null && item['value'] != null) {
          handleDynamicField(item['label'].toString(), item['value']);
        }
      }
    }

    if (parsed['extractedFields'] is Map) {
      (parsed['extractedFields'] as Map).forEach((k, v) {
        handleDynamicField(k.toString(), v);
      });
    }

    parsed.forEach((k, v) {
      handleDynamicField(k, v);
    });

    if (summaryEntries.isEmpty &&
        medications.isEmpty &&
        labs.isEmpty &&
        (notesText == null || notesText.isEmpty) &&
        allRecommendations.isEmpty &&
        additionalEntries.isEmpty) {
      return _mutedMessage('No clinical details recorded.');
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (isUnverifiedOcr) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF3C7),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              'OCR-extracted document information (not clinician observations)',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF92400E),
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (summaryEntries.isNotEmpty) ...[
          _buildSectionHeader('Document Summary', Icons.description_outlined, const Color(0xFF28006D)),
          const SizedBox(height: 6),
          ...summaryEntries.map(_buildKeyValueRow),
          const SizedBox(height: 10),
        ],
        if (medications.isNotEmpty) ...[
          _buildSectionHeader('Medication Details', Icons.medication_outlined, const Color(0xFF28006D)),
          const SizedBox(height: 6),
          ...medications.map(_buildMedicationItem),
          const SizedBox(height: 10),
        ],
        if (labs.isNotEmpty) ...[
          _buildSectionHeader('Lab Results', Icons.science_outlined, const Color(0xFF006971)),
          const SizedBox(height: 6),
          ...labs.map(_buildLabItem),
          const SizedBox(height: 10),
        ],
        if (notesText != null && notesText.isNotEmpty) ...[
          _buildSectionHeader('Document Notes', Icons.notes_outlined, const Color(0xFF0F766E)),
          const SizedBox(height: 6),
          Text(
            notesText,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              height: 1.5,
              color: const Color(0xFF334155),
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (allRecommendations.isNotEmpty) ...[
          _buildSectionHeader('Recommendations', Icons.recommend_outlined, const Color(0xFF1D4ED8)),
          const SizedBox(height: 6),
          ...allRecommendations.map((r) => _buildBulletItem(_stringifyValue(r))),
          const SizedBox(height: 10),
        ],
        if (additionalEntries.isNotEmpty) ...[
          _buildSectionHeader('Additional Details', Icons.info_outline_rounded, const Color(0xFF475569)),
          const SizedBox(height: 6),
          ...additionalEntries.map(_buildKeyValueRow),
        ],
      ],
    );
  }

  Widget _mutedMessage(String message) {
    return Text(
      message,
      style: plainTextStyle ??
          GoogleFonts.plusJakartaSans(
            fontSize: 14,
            height: 1.5,
            color: const Color(0xFF64748B),
          ),
    );
  }

  Widget _buildKeyValueRow(MapEntry<String, String> e) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 125,
            child: Text(
              e.key,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF64748B),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              e.value,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: const Color(0xFF1E293B),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<dynamic> _asList(dynamic value) {
    if (value is List) return value;
    return const [];
  }

  String _stringifyValue(dynamic v) {
    if (v == null) return '';
    if (v is String) {
      final t = v.trim();
      if (t.startsWith('{')) {
        final decoded = tryParseJsonMap(t);
        if (decoded != null) {
          if (decoded.containsKey('_malformedOcr')) return '';
          return _stringifyValue(decoded);
        }
      }
      return t;
    }
    if (v is num || v is bool) return v.toString();
    if (v is List) {
      return v.map(_stringifyValue).where((s) => s.isNotEmpty).join(', ');
    }
    if (v is Map) {
      return v.entries
          .where((e) => !_technicalKeys.contains(_normalizeKey(e.key.toString())))
          .map((e) => '${formatLabel(e.key.toString())}: ${_stringifyValue(e.value)}')
          .where((s) => !s.endsWith(': '))
          .join(' • ');
    }
    return v.toString().trim();
  }

  Widget _buildSectionHeader(String title, IconData icon, Color color) {
    return Row(
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 6),
        Text(
          title,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }

  Widget _buildMedicationItem(dynamic item) {
    if (item is Map) {
      final name = (item['name'] ?? item['drugName'] ?? item['medicine'] ?? 'Medication').toString().trim();
      final strength = item['strength']?.toString().trim();
      final dosageParts = [
        if (item['dosage'] != null && item['dosage'].toString().trim().isNotEmpty)
          'Dosage: ${item['dosage'].toString().trim()}',
        if (item['frequency'] != null && item['frequency'].toString().trim().isNotEmpty)
          'Frequency: ${item['frequency'].toString().trim()}',
        if (item['duration'] != null && item['duration'].toString().trim().isNotEmpty)
          'Duration: ${item['duration'].toString().trim()}',
      ];
      final instructions = item['instructions']?.toString().trim();
      return Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              strength != null && strength.isNotEmpty ? '$name ($strength)' : name,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF1E293B),
              ),
            ),
            if (dosageParts.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                dosageParts.join(' • '),
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  color: const Color(0xFF475569),
                ),
              ),
            ],
            if (instructions != null && instructions.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Dosage and Instructions: $instructions',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  color: const Color(0xFF334155),
                ),
              ),
            ],
          ],
        ),
      );
    }
    return _buildBulletItem(_stringifyValue(item));
  }

  Widget _buildLabItem(dynamic item) {
    if (item is Map) {
      final test = (item['testName'] ?? item['test'] ?? item['name'] ?? item['parameter'] ?? 'Test').toString();
      final value = (item['value'] ?? item['result'] ?? '').toString();
      final unit = (item['unit'] ?? '').toString();
      final ref = (item['referenceRange'] ?? '').toString();
      final resultText = [value, unit].where((s) => s.trim().isNotEmpty).join(' ');
      final suffix = ref.trim().isNotEmpty ? ' (Ref: $ref)' : '';
      return _buildBulletItem(resultText.isNotEmpty ? '$test: $resultText$suffix' : test);
    }
    return _buildBulletItem(_stringifyValue(item));
  }

  Widget _buildBulletItem(String text) {
    if (text.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Icon(Icons.circle, size: 5, color: Color(0xFF475569)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text.trim(),
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                height: 1.4,
                color: const Color(0xFF1E293B),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
