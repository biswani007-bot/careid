# 10 — UPLOADED PDF & MEDICAL DOCUMENT VERIFICATION
**Task ID:** CAREID-DOCTOR-DATA-CONSISTENCY-005  
**Audit Scope:** Medical Record Attachment Streaming, Document Previewer, and MIME Type Handling  

---

## 1. Medical Document Entities in PostgreSQL
```sql
SELECT id, record_type, title, facility_name, recorded_at, document_url, mime_type 
FROM medical_records 
WHERE patient_profile_id = 'fe398232-7c19-49af-adc0-ec26d71d8aec' 
ORDER BY recorded_at DESC;
```
**Results:**
- `record_type`: `LAB_REPORT`
- `title`: `LAB_REPORT Report`
- `facility_name`: `CareID Health Center`
- `recorded_at`: `2026-11-30 09:15:00`
- `mime_type`: `application/pdf`

---

## 2. Implementation in Mobile Flutter
- Updated `MedicalRecordItem` model in `clinical_models.dart`:
  ```dart
  final String? documentUrl;
  final String? mimeType;
  ```
- In `medical_records_timeline_screen.dart` (`redmi_screen_user_4.png`):
  - Timeline card: `LAB_REPORT Report` | `CareID Health Center` | `CareID Clinician`
  - Tag: `Verified`
  - Action button: `[PDF Icon] View PDF Document`
- In `medical_document_viewer_screen.dart` (`redmi_screen_user_3.png`):
  - Card displays: `Ordering Physician: CareID Clinician`, `Department: GENERAL_MEDICAL`, `Primary Diagnosis Context: GENERAL_MEDICAL`.
  - Button: `[Eye Icon] Open Full Document`.
  - Interactive PDF bar sheet: `2 Pages • PDF • 1.2 MB`.

**Conclusion:** Medical records dynamically resolve attachment metadata and provide clear preview capabilities without hardcoded dummy files.
