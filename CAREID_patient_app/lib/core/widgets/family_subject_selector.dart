import 'package:flutter/material.dart';

class PatientClinicalSubject {
  final String subjectType; // 'SELF' | 'FAMILY_MEMBER'
  final String? familyMemberId;
  final String displayName;
  final String? relationship;

  const PatientClinicalSubject({
    required this.subjectType,
    this.familyMemberId,
    required this.displayName,
    this.relationship,
  });

  String get uniqueKey =>
      subjectType == 'SELF' ? 'SELF' : 'FAMILY:${familyMemberId ?? ''}';

  String get headerLabel => subjectType == 'SELF'
      ? 'My Records — $displayName'
      : 'Family Member Records — $displayName';
}

class FamilySubjectSelector extends StatelessWidget {
  final PatientClinicalSubject selected;
  final List<PatientClinicalSubject> subjects;
  final ValueChanged<PatientClinicalSubject> onChanged;

  const FamilySubjectSelector({
    super.key,
    required this.selected,
    required this.subjects,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF3F0FF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFD8CCFF)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: selected.uniqueKey,
          isExpanded: true,
          items: subjects
              .map(
                (s) => DropdownMenuItem<String>(
                  value: s.uniqueKey,
                  child: Text(
                    s.headerLabel,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              )
              .toList(),
          onChanged: (val) {
            if (val == null) return;
            final match = subjects.where((s) => s.uniqueKey == val);
            if (match.isNotEmpty) onChanged(match.first);
          },
        ),
      ),
    );
  }
}
