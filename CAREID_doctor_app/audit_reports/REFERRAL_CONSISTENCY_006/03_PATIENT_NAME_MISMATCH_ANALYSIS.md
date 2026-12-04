# CAREID-DOCTOR-REFERRAL-CONSISTENCY-006: Patient Name Mismatch Analysis

**Target File:** `D:\careid\CAREID_doctor_app\audit_reports\REFERRAL_CONSISTENCY_006\03_PATIENT_NAME_MISMATCH_ANALYSIS.md`  
**Execution Timestamp:** 2026-11-30T17:15:30+05:30  
**Defect Reference:** Mobile Referral Card displaying `Patient #3896bc97` instead of authentic patient name.

---

## 1. Problem Description

On the Doctor Flutter Mobile App Referral Hub, all referral cards displayed generic placeholder text formatted as `Patient #3896bc97` (derived from the first 8 characters of patient UUID `3896bc97-bd3b-40ae-80c1-0cc0455ca3a4`), whereas the Doctor Web application correctly displayed the patient's real name: `Biswa Patient`.

---

## 2. Root Cause Audit

### 2.1 Backend API Behavior
When `/api/v1/referrals/my-outgoing` or `/api/v1/referrals/my-incoming` is invoked, the NestJS `ReferralService` executes `enrichReferralList()`:
```typescript
async enrichReferralList(referrals: PatientReferral[]): Promise<ReferralDto[]> {
  // Queries patients table by patient_id
  // Populates dto.patient = { id, fullName, firstName, lastName, patientNumber, ... }
  // Populates dto.referringDoctor, dto.receivingDoctor, dto.referringFacility, dto.receivingFacility
}
```
Direct curl test to `/api/v1/referrals/my-outgoing` verified that the backend returns:
```json
{
  "id": "f80e79eb-1bc4-47cf-8a29-e88225e3d748",
  "referralCode": "REF-2026-00007",
  "patientId": "3896bc97-bd3b-40ae-80c1-0cc0455ca3a4",
  "patient": {
    "id": "3896bc97-bd3b-40ae-80c1-0cc0455ca3a4",
    "fullName": "Biswa Patient",
    "firstName": "Biswa",
    "lastName": "Patient",
    "patientNumber": "PT-CAREID-2026-0004",
    "gender": "MALE",
    "dob": "1995-05-15"
  }
}
```

### 2.2 Flutter Data Model Gap
In `CAREID_doctor_app/lib/data/models/api_models.dart`, the `ReferralModel` class definition was missing the `patient` object mapping:
```dart
// BEFORE:
class ReferralModel {
  final String id;
  final String patientId;
  ...
  factory ReferralModel.fromJson(Map<String, dynamic> json) {
    return ReferralModel(
      id: json['id'] ?? '',
      patientId: json['patientId'] ?? '',
      // 'patient' key was completely ignored!
    );
  }
}
```

### 2.3 Flutter UI Fallback
In `CAREID_doctor_app/lib/features/referrals/referral_dashboard_screen.dart`, the `_mapToUI()` method fell back directly to truncating the raw UUID:
```dart
// BEFORE:
final shortId = r.patientId.length >= 8 ? r.patientId.substring(0, 8) : r.patientId;
return ReferralItem(
  patientName: 'Patient #$shortId', // <--- Bug
  careId: 'ID: #$shortId',           // <--- Bug
  ...
);
```

---

## 3. Targeted Remediation

### 3.1 Model Expansion
Updated `ReferralModel` in `lib/data/models/api_models.dart`:
```dart
class ReferralModel {
  ...
  final Map<String, dynamic>? patient;
  final Map<String, dynamic>? referringDoctor;
  final Map<String, dynamic>? receivingDoctor;
  final Map<String, dynamic>? referringFacility;
  final Map<String, dynamic>? receivingFacility;

  ReferralModel({
    ...
    this.patient,
    this.referringDoctor,
    this.receivingDoctor,
    this.referringFacility,
    this.receivingFacility,
  });

  factory ReferralModel.fromJson(Map<String, dynamic> json) {
    return ReferralModel(
      ...
      patient: json['patient'] as Map<String, dynamic>?,
      referringDoctor: json['referringDoctor'] as Map<String, dynamic>?,
      receivingDoctor: json['receivingDoctor'] as Map<String, dynamic>?,
      referringFacility: json['referringFacility'] as Map<String, dynamic>?,
      receivingFacility: json['receivingFacility'] as Map<String, dynamic>?,
    );
  }
}
```

### 3.2 UI Mapping Resolution
Updated `_mapToUI()` in `lib/features/referrals/referral_dashboard_screen.dart`:
```dart
String pName = 'Patient';
if (r.patient != null) {
  final pMap = r.patient!;
  pName = pMap['fullName'] ??
          (pMap['firstName'] != null
              ? '${pMap['firstName']} ${pMap['lastName'] ?? ''}'.trim()
              : null) ??
          'Patient';
}

final mrn = r.patient?['patientNumber'] ?? r.patient?['mrn'];
final displayCareId = mrn != null ? 'ID: $mrn' : 'ID: $careId';
```

---

## 4. Verification Evidence

1. **Before:** Mobile showed `Patient #3896bc97` and `ID: #3896bc97`.
2. **After:** Rebuilt APK installed on Redmi 8A (`efe59a450606`). Device screenshot `redmi_screen_006_referrals.png` confirms:
   - Patient Name: **`Biswa Patient`**
   - Patient Identifier: **`ID: PT-CAREID-2026-0004`**
3. **Cross-Platform Parity:** Doctor Web and Doctor Mobile now display the identical authentic patient name and identifier.
