import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Returns true when an extracted-field label represents raw OCR document text.
bool isRawTextFieldLabel(String rawLabel) {
  final normalized = rawLabel.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  return normalized == 'rawtext' ||
      normalized == 'originaltext' ||
      normalized == 'originalextractedtext' ||
      normalized == 'extractedtext' ||
      normalized == 'ocrtext' ||
      normalized == 'ocrrawtext' ||
      normalized == 'fulltext';
}

/// Formats a vital measurement value without duplicating or conflicting with
/// units already present in [rawValue]. Never converts or changes numbers.
String formatVitalValue(String rawValue, String defaultUnit) {
  final value = rawValue.trim();
  if (value.isEmpty) return '';
  final unit = defaultUnit.trim();
  if (unit.isEmpty) return value;

  final lowerValue = value.toLowerCase();
  final lowerUnit = unit.toLowerCase();

  bool hasUnit = false;
  if (lowerUnit == 'mmhg') {
    hasUnit = RegExp(r'\bmm\s*hg\b', caseSensitive: false).hasMatch(value);
  } else if (lowerUnit == 'bpm') {
    hasUnit = RegExp(r'\b(bpm|beats\s*/?\s*min|/min)\b', caseSensitive: false).hasMatch(value);
  } else if (lowerUnit == '°c' || lowerUnit == '°f' || lowerUnit == 'c' || lowerUnit == 'f') {
    hasUnit = RegExp(r'(°\s*[cfCF]|deg(?:rees?)?\s*[cfCF]|\b\d+(?:\.\d+)?\s*[cfCF]\b)').hasMatch(value);
  } else if (lowerUnit == '/min') {
    hasUnit = RegExp(r'(/min|\bbreaths?\b|\bbpm\b|\brpm\b|\bper\s+min)', caseSensitive: false).hasMatch(value);
  } else if (lowerUnit == '%') {
    hasUnit = lowerValue.contains('%') || RegExp(r'\bpercent\b', caseSensitive: false).hasMatch(value);
  } else {
    hasUnit = lowerValue.contains(lowerUnit);
  }

  return hasUnit ? value : '$value $unit';
}

/// Recognizable clinical section / document headings used strictly for visual
/// emphasis when already present in the source OCR text.
final List<String> _knownHeadings = [
  'patient information',
  'reason for consultation',
  'clinical observations & vitals',
  'clinical observations and vitals',
  'clinical observations',
  'assessment / diagnosis',
  'assessment/diagnosis',
  'summary plan & recommendations',
  'summary plan and recommendations',
  'summary plan',
  'recommendations & follow-up',
  'recommendations',
  'follow-up',
  'follow up',
  'electronic signature',
  'physical examination',
  'physical exam',
  'review of systems',
  'chief complaint',
  'history of present illness',
  'vital signs',
  'vitals',
  'assessment',
  'diagnosis',
  'impression',
  'medications',
  'allergies',
  'cardiovascular',
  'respiratory',
  'musculoskeletal',
  'neurological',
  'psychiatric',
  'extremities',
  'abdomen',
  'heent',
  'general',
  'skin',
  'plan',
];

bool _isStandaloneHeading(String line) {
  final cleaned = line
      .trim()
      .replaceAll(RegExp(r'^[#*\-–—•\s]+'), '')
      .replaceAll(RegExp(r'[:\s]+$'), '')
      .toLowerCase();
  if (cleaned.isEmpty || cleaned.length > 52) return false;
  if (_knownHeadings.contains(cleaned)) return true;
  // All-caps short heading line (e.g. "ASSESSMENT / DIAGNOSIS")
  final alphaOnly = cleaned.replaceAll(RegExp(r'[^a-z]'), '');
  return alphaOnly.length >= 4 &&
      line.trim().length <= 42 &&
      !line.contains('.') &&
      line.trim() == line.trim().toUpperCase();
}

({String label, String body})? _splitInlineSectionLabel(String line) {
  final colonIdx = line.indexOf(':');
  if (colonIdx <= 0 || colonIdx > 38) return null;
  final rawLabel = line.substring(0, colonIdx).trim();
  final body = line.substring(colonIdx + 1).trim();
  if (body.isEmpty) return null;
  final norm = rawLabel.toLowerCase();
  if (_knownHeadings.contains(norm)) {
    return (label: rawLabel, body: body);
  }
  return null;
}

({String marker, String text})? _splitListLine(String line) {
  final numbered = RegExp(r'^(\d+[.)])\s+(.+)$').firstMatch(line);
  if (numbered != null) {
    return (marker: numbered.group(1)!, text: numbered.group(2)!);
  }
  final bulleted = RegExp(r'^([\-•*])\s+(.+)$').firstMatch(line);
  if (bulleted != null) {
    return (marker: '•', text: bulleted.group(2)!);
  }
  return null;
}

/// Renders original clinical / OCR text with paragraph spacing, comfortable
/// line height, visual heading distinction, and preserved list indentation.
/// Never alters, summarizes, or drops any source text.
class FormattedClinicalText extends StatelessWidget {
  final String text;
  final Color headingColor;
  final Color bodyColor;
  final double fontSize;
  final double lineHeight;

  const FormattedClinicalText({
    super.key,
    required this.text,
    this.headingColor = const Color(0xFF0F766E),
    this.bodyColor = const Color(0xFF334155),
    this.fontSize = 14,
    this.lineHeight = 1.55,
  });

  @override
  Widget build(BuildContext context) {
    final normalized = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final rawLines = normalized.split('\n');
    final widgets = <Widget>[];

    for (var i = 0; i < rawLines.length; i++) {
      final line = rawLines[i].trim();
      if (line.isEmpty) {
        if (widgets.isNotEmpty) {
          widgets.add(const SizedBox(height: 8));
        }
        continue;
      }

      if (_isStandaloneHeading(line)) {
        if (widgets.isNotEmpty) {
          widgets.add(const SizedBox(height: 12));
        }
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              line,
              style: GoogleFonts.plusJakartaSans(
                fontSize: fontSize - 0.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.2,
                height: 1.35,
                color: headingColor,
              ),
            ),
          ),
        );
        continue;
      }

      final inline = _splitInlineSectionLabel(line);
      if (inline != null) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '${inline.label}: ',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: fontSize,
                      fontWeight: FontWeight.w700,
                      height: lineHeight,
                      color: headingColor,
                    ),
                  ),
                  TextSpan(
                    text: inline.body,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: fontSize,
                      fontWeight: FontWeight.w400,
                      height: lineHeight,
                      color: bodyColor,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        continue;
      }

      final listItem = _splitListLine(line);
      if (listItem != null) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: listItem.marker == '•' ? 16 : 26,
                  child: Text(
                    listItem.marker,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: fontSize,
                      fontWeight: FontWeight.w700,
                      height: lineHeight,
                      color: headingColor,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    listItem.text,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: fontSize,
                      fontWeight: FontWeight.w400,
                      height: lineHeight,
                      color: bodyColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
        continue;
      }

      widgets.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 5),
          child: Text(
            line,
            style: GoogleFonts.plusJakartaSans(
              fontSize: fontSize,
              fontWeight: FontWeight.w400,
              height: lineHeight,
              color: bodyColor,
            ),
          ),
        ),
      );
    }

    if (widgets.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: widgets,
    );
  }
}

/// Full-width soft container for original OCR extracted text with compact
/// preview and expand/collapse toggle. Never truncates stored content.
class ExpandableExtractedTextCard extends StatefulWidget {
  final String text;
  final int previewLines;
  final int previewMaxChars;

  const ExpandableExtractedTextCard({
    super.key,
    required this.text,
    this.previewLines = 6,
    this.previewMaxChars = 420,
  });

  @override
  State<ExpandableExtractedTextCard> createState() =>
      _ExpandableExtractedTextCardState();
}

class _ExpandableExtractedTextCardState
    extends State<ExpandableExtractedTextCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final fullText = widget.text.replaceAll('\r\n', '\n').replaceAll('\r', '\n').trim();
    final lines = fullText.split('\n');
    final needsCollapse =
        lines.length > widget.previewLines || fullText.length > widget.previewMaxChars;

    String displayedText = fullText;
    if (needsCollapse && !_expanded) {
      final slice = lines.take(widget.previewLines).join('\n');
      displayedText = slice.length > widget.previewMaxChars
          ? '${slice.substring(0, widget.previewMaxChars).trimRight()}…'
          : '$slice…';
    }

    return Container(
      key: const Key('original_extracted_text_card'),
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FormattedClinicalText(
            text: displayedText,
            headingColor: const Color(0xFF0F172A),
            bodyColor: const Color(0xFF334155),
            fontSize: 13.5,
            lineHeight: 1.55,
          ),
          if (needsCollapse) ...[
            const SizedBox(height: 8),
            const Divider(height: 1, color: Color(0xFFE2E8F0)),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const Key('toggle_extracted_text_button'),
                onPressed: () => setState(() => _expanded = !_expanded),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  minimumSize: const Size(0, 34),
                  foregroundColor: const Color(0xFF0284C7),
                ),
                icon: Icon(
                  _expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                  size: 18,
                ),
                label: Text(
                  _expanded ? 'Show less' : 'Show full extracted text',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
