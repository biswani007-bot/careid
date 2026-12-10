import 'package:flutter/material.dart';

class ClinicalSubject {
  final String
  subjectType; // 'SELF' | 'FAMILY_MEMBER' (accepts 'PATIENT' as alias for 'SELF')
  final String patientProfileId;
  final String? familyMemberId;
  final String displayName;
  final String? bookingUserName;
  final String? relationship;
  final String? consentStatus;

  const ClinicalSubject({
    required this.subjectType,
    required this.patientProfileId,
    this.familyMemberId,
    required this.displayName,
    this.bookingUserName,
    this.relationship,
    this.consentStatus,
  });

  String get normalizedSubjectType {
    final upper = subjectType.trim().toUpperCase();
    if (upper == 'FAMILY_MEMBER' ||
        (familyMemberId != null && familyMemberId!.isNotEmpty)) {
      return 'FAMILY_MEMBER';
    }
    return 'SELF';
  }

  bool get isFamilyMember => normalizedSubjectType == 'FAMILY_MEMBER';

  String get uniqueKey =>
      '$normalizedSubjectType:$patientProfileId:${familyMemberId ?? 'SELF'}';

  String get formattedLabel {
    if (isFamilyMember &&
        bookingUserName != null &&
        bookingUserName!.isNotEmpty) {
      return '$displayName ($bookingUserName)';
    }
    return displayName;
  }
}

class ClinicalSubjectSelector extends StatelessWidget {
  final ClinicalSubject? selected;
  final List<ClinicalSubject> subjects;
  final ValueChanged<ClinicalSubject> onChanged;

  const ClinicalSubjectSelector({
    super.key,
    required this.selected,
    required this.subjects,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    if (selected == null && subjects.isEmpty) {
      return const SizedBox.shrink();
    }

    final isCompact = MediaQuery.sizeOf(context).width < 360;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: isCompact ? 10 : 12,
        vertical: 10,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFFF3F0FF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFD8CCFF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'CLINICAL SUBJECT',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: Color(0xFF4B2AAD),
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 6),
          if (selected != null)
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  selected!.formattedLabel,
                  softWrap: true,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1A1A2E),
                  ),
                ),
                Chip(
                  label: Text(
                    selected!.isFamilyMember ? 'Family Member' : 'Self',
                    style: const TextStyle(fontSize: 11),
                  ),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                ),
                if (selected!.relationship != null &&
                    selected!.relationship!.isNotEmpty)
                  Text(
                    '(${selected!.relationship})',
                    style: const TextStyle(fontSize: 12, color: Colors.black54),
                  ),
              ],
            ),
          if (subjects.length > 1) ...[
            const SizedBox(height: 6),
            DropdownButtonFormField<String>(
              initialValue: selected?.uniqueKey,
              isExpanded: true,
              decoration: const InputDecoration(
                isDense: true,
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(),
              ),
              items: subjects
                  .map(
                    (s) => DropdownMenuItem<String>(
                      value: s.uniqueKey,
                      child: Text(s.formattedLabel),
                    ),
                  )
                  .toList(),
              onChanged: (val) {
                if (val == null) return;
                final match = subjects.where((s) => s.uniqueKey == val);
                if (match.isNotEmpty) onChanged(match.first);
              },
            ),
          ],
        ],
      ),
    );
  }
}
