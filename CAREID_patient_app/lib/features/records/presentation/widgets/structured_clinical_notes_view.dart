import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Renders clinical notes / observations cleanly.
/// If [rawText] is a JSON-encoded OCR payload (starts with `{`), it parses the
/// structured fields into readable, document-specific sections:
/// - Prescription medicines
/// - Lab results
/// - Clinical notes
/// - Recommendations
/// - Additional details
/// Otherwise, it renders [rawText] as plain text.
class StructuredClinicalNotesView extends StatelessWidget {
  final String rawText;
  final TextStyle? plainTextStyle;

  const StructuredClinicalNotesView({
    super.key,
    required this.rawText,
    this.plainTextStyle,
  });

  static Map<String, dynamic>? tryParseJsonMap(String? text) {
    if (text == null) return null;
    final trimmed = text.trim();
    if (!trimmed.startsWith('{') || !trimmed.endsWith('}')) return null;
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {
      return null;
    }
    return null;
  }

  static String formatLabel(String key) {
    final spaced = key
        .replaceAllMapped(RegExp(r'([a-z])([A-Z])'), (m) => '${m[1]} ${m[2]}')
        .replaceAll('_', ' ')
        .trim();
    if (spaced.isEmpty) return key;
    return spaced[0].toUpperCase() + spaced.substring(1);
  }

  static Map<String, dynamic>? tryParseLegacyOcrText(String? text) {
    if (text == null) return null;
    final trimmed = text.trim();
    if (!trimmed.contains('Document field:') &&
        !trimmed.contains('Documented medicine:') &&
        !trimmed.contains('Documented lab result:')) {
      return null;
    }
    final meds = <Map<String, dynamic>>[];
    final labs = <Map<String, dynamic>>[];
    final additional = <Map<String, dynamic>>[];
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
      if (line.isEmpty) continue;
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
          additional.addAll(parsed.entries.map((e) => {'label': e.key, 'value': e.value}));
        }
      } else if (line.startsWith('Clinical notes:')) {
        notes = line.substring('Clinical notes:'.length).trim();
      } else if (line.startsWith('Document patient name:')) {
        additional.add({
          'label': 'Document patient name',
          'value': line.substring('Document patient name:'.length).trim(),
        });
      }
    }
    if (meds.isEmpty && labs.isEmpty && additional.isEmpty && (notes == null || notes.isEmpty)) {
      return null;
    }
    return {
      'source': 'PATIENT_OCR_CONFIRMED',
      'verifiedByClinician': false,
      if (meds.isNotEmpty) 'medications': meds,
      if (labs.isNotEmpty) 'laboratoryInvestigations': labs,
      if (notes != null && notes.isNotEmpty) 'clinicalNotes': notes,
      if (additional.isNotEmpty) 'additionalFields': additional,
    };
  }

  @override
  Widget build(BuildContext context) {
    final parsed = tryParseJsonMap(rawText) ?? tryParseLegacyOcrText(rawText);
    if (parsed == null) {
      return Text(
        rawText.trim(),
        style: plainTextStyle ??
            GoogleFonts.plusJakartaSans(
              fontSize: 14,
              height: 1.5,
              color: const Color(0xFF334155),
            ),
      );
    }

    final isUnverifiedOcr =
        parsed['verifiedByClinician'] == false || parsed['source'] == 'PATIENT_OCR_CONFIRMED';

    final medications = _asList(parsed['medications'] ?? parsed['medicines']);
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

    final additionalEntries = <MapEntry<String, String>>[];
    const handledKeys = {
      'schemaVersion',
      'source',
      'verifiedByClinician',
      'medications',
      'medicines',
      'laboratoryInvestigations',
      'results',
      'clinicalMeasurements',
      'recommendations',
      'advisedInvestigations',
      'clinicalNotes',
      'summaryText',
      'personalNotes',
      'observations',
      'summary',
      'extractedFields',
    };

    if (parsed['additionalFields'] is List) {
      for (final item in (parsed['additionalFields'] as List)) {
        if (item is Map && item['label'] != null && item['value'] != null) {
          final label = formatLabel(item['label'].toString());
          final val = _stringifyValue(item['value']);
          if (label.isNotEmpty && val.isNotEmpty) {
            additionalEntries.add(MapEntry(label, val));
          }
        }
      }
    }

    if (parsed['extractedFields'] is Map) {
      (parsed['extractedFields'] as Map).forEach((k, v) {
        final val = _stringifyValue(v);
        if (val.isNotEmpty) {
          additionalEntries.add(MapEntry(formatLabel(k.toString()), val));
        }
      });
    }

    parsed.forEach((k, v) {
      if (handledKeys.contains(k)) return;
      if (k == 'additionalFields' && v is List) return;
      final val = _stringifyValue(v);
      if (val.isNotEmpty) {
        additionalEntries.add(MapEntry(formatLabel(k), val));
      }
    });

    if (medications.isEmpty &&
        labs.isEmpty &&
        (notesText == null || notesText.isEmpty) &&
        allRecommendations.isEmpty &&
        additionalEntries.isEmpty) {
      return Text(
        'No clinical details recorded.',
        style: plainTextStyle ??
            GoogleFonts.plusJakartaSans(
              fontSize: 14,
              height: 1.5,
              color: const Color(0xFF64748B),
            ),
      );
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
              'Patient-reviewed OCR extraction (unverified by clinician)',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF92400E),
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (medications.isNotEmpty) ...[
          _buildSectionHeader('Prescription medicines', Icons.medication_outlined, const Color(0xFF28006D)),
          const SizedBox(height: 6),
          ...medications.map((m) => _buildMedicationItem(m)),
          const SizedBox(height: 12),
        ],
        if (labs.isNotEmpty) ...[
          _buildSectionHeader('Lab results', Icons.science_outlined, const Color(0xFF006971)),
          const SizedBox(height: 6),
          ...labs.map((l) => _buildLabItem(l)),
          const SizedBox(height: 12),
        ],
        if (notesText != null && notesText.isNotEmpty) ...[
          _buildSectionHeader('Clinical notes', Icons.notes_outlined, const Color(0xFF0F766E)),
          const SizedBox(height: 6),
          Text(
            notesText,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 14,
              height: 1.5,
              color: const Color(0xFF334155),
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (allRecommendations.isNotEmpty) ...[
          _buildSectionHeader('Recommendations', Icons.recommend_outlined, const Color(0xFF1D4ED8)),
          const SizedBox(height: 6),
          ...allRecommendations.map((r) => _buildBulletItem(_stringifyValue(r))),
          const SizedBox(height: 12),
        ],
        if (additionalEntries.isNotEmpty) ...[
          _buildSectionHeader('Additional details', Icons.info_outline_rounded, const Color(0xFF475569)),
          const SizedBox(height: 6),
          ...additionalEntries.map(
            (e) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 120,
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
            ),
          ),
        ],
      ],
    );
  }

  List<dynamic> _asList(dynamic value) {
    if (value is List) return value;
    return const [];
  }

  String _stringifyValue(dynamic v) {
    if (v == null) return '';
    if (v is String) return v.trim();
    if (v is num || v is bool) return v.toString();
    if (v is List) {
      return v.map(_stringifyValue).where((s) => s.isNotEmpty).join(', ');
    }
    if (v is Map) {
      return v.entries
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
      final name = (item['name'] ?? item['drugName'] ?? item['medicine'] ?? 'Medication').toString();
      final parts = [
        item['dosage']?.toString(),
        item['frequency']?.toString(),
        item['duration']?.toString(),
      ].where((s) => s != null && s.trim().isNotEmpty).join(' • ');
      return _buildBulletItem(parts.isNotEmpty ? '$name ($parts)' : name);
    }
    return _buildBulletItem(_stringifyValue(item));
  }

  Widget _buildLabItem(dynamic item) {
    if (item is Map) {
      final test = (item['testName'] ?? item['name'] ?? item['parameter'] ?? 'Test').toString();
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
