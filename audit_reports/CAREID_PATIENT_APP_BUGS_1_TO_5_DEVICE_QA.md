# CareID Patient App — Bugs #1–5 Physical Device Installation & Live QA Report

**Date:** 2026-12-16  
**Target App:** `D:\careid\CAREID_patient_app` (`applicationId`: `com.example.care_id_doctor_app`)  
**Device Model / OS:** `A001T` (`GalaxianIND`), Android 16 (API 36), `android-arm64`  
**Device ID:** `0025565BN000479`  
**Local Backend:** `http://127.0.0.1:3001/api/v1` (`careid-integration-backend` Up/healthy, `HTTP 200` on `/api/v1/health`, forwarded via `adb -s 0025565BN000479 reverse tcp:3001 tcp:3001`)  

---

## Summary Matrix

| Bug | Description | Device QA Result | Overall Status |
|---|---|---|---|
| **Bug #1** | Oncology doctor profile showing hardcoded Cardiology (`Mount Sinai`, `August 15, 2023`, `Preventive Cardiology`, `5 Care Documents`) | Verified on device (`before_bug1_oncology_profile.png` & `before_bug1_oncology_profile_2.png`): `Dr. swagat prakash` (Oncology) displays `Affiliation not provided`, `No prior visits / Not yet recorded`, `0 Care Documents / No records shared yet`, `Primary Clinical Focus: Oncology`. `P1-04` widget test passed. | **PASS** |
| **Bug #2** | Medical Information displays hardcoded `Dr. Julian Vance — Endocrinology Specialist` | Verified on device (`before_bug2_bug3_med_info.png`): displays `PRIMARY PHYSICIAN: No primary physician assigned`. `P1-01 & P1-02` widget test passed. | **PASS** |
| **Bug #3** | Vaccination Status shows `Up-to-date` / `Verified Digital Record` with 0 records | Verified on device (`before_bug2_bug3_med_info.png`): displays `VACCINATION STATUS: No vaccination records available / Not yet recorded`. `P1-01 & P1-02` widget test passed. | **PASS** |
| **Bug #4** | Record Details / Records / Family screens display hardcoded stock doctor/dentist photograph (`assets/images/patient_avatar.png` / `doctor_male_avatar.png`) instead of actual patient avatar / neutral placeholder | Fixed across 8 files; rebuilt, installed (`adb install -r`), launched, and verified on device across `Medical Records` (`after_bug4_medical_records.png`), `Dental Records` (`after_bug4_dental_records.png`), `Dental Record Details` (`after_bug4_dental_detail.png`), `Vision Records` (`after_bug4_vision_records.png`), `Vision Record Details` (`after_bug4_vision_detail.png`), `Family Management` (`after_bug4_family_dashboard.png`), and `Family Member List` (`before_bug4_shared_records.png`, showing neutral `Icons.person_outline_rounded` placeholders for members without photos). `P1-03` & `family_member_photo_test.dart` passed. | **PASS** |
| **Bug #5** | `Click here to invite your provider to CareID` only displays a snackbar | Verified on newly installed build (`after_bug5_invite_provider.png`): tapping `Click here to invite your provider to CareID` still shows only `SnackBar('Provider invitation sheet opening...')`. No provider-invitation backend API or UI screen exists in `backend` or `CAREID_patient_app`. | **BLOCKED** |

---

## Environment, Build, Install & Launch Results

1. **Device Detection (`adb devices -l` / `flutter devices`):**
   - `0025565BN000479` — `device product:GalaxianIND model:A001T device:Galaxian`, Android 16 (API 36), `android-arm64`.
2. **Local Backend Connectivity:**
   - `careid-integration-backend` running and healthy; `GET http://127.0.0.1:3001/api/v1/health` returned `200`.
   - `adb -s 0025565BN000479 reverse tcp:3001 tcp:3001` active.
3. **Build (`flutter pub get` + `flutter build apk --debug --dart-define=USE_LOCAL_BACKEND=true`):**
   - Succeeded (`build\app\outputs\flutter-apk\app-debug.apk`).
4. **Install (`adb -s 0025565BN000479 install -r ...`):**
   - `Performing Streamed Install` → `Success` (existing app data/session preserved).
5. **Launch (`adb -s 0025565BN000479 shell monkey -p com.example.care_id_doctor_app ...`):**
   - Launched cleanly (`Events injected: 1`), authenticated session preserved (`PhaseThreeA Synthetic54928981`).

---

## Code Changes Applied (Bug #4)

Replaced hardcoded `assets/images/patient_avatar.png` (a stock dentist/doctor photo) and `assets/images/doctor_male_avatar.png` with `ListenableBuilder(listenable: DemoPatientProfileStore.instance, ...)` + `CareIDAvatarImage(avatarUrl: DemoPatientProfileStore.instance.currentProfile.avatarAsset, ...)` (or neutral `Icons.person` fallback) in:

1. `D:\careid\CAREID_patient_app\lib\features\records\presentation\pages\medical_records_page.dart`
2. `D:\careid\CAREID_patient_app\lib\features\records\presentation\pages\dental_records_page.dart`
3. `D:\careid\CAREID_patient_app\lib\features\records\presentation\pages\vision_records_page.dart`
4. `D:\careid\CAREID_patient_app\lib\features\records\presentation\pages\dental_record_detail_page.dart`
5. `D:\careid\CAREID_patient_app\lib\features\records\presentation\pages\vision_record_detail_page.dart`
6. `D:\careid\CAREID_patient_app\lib\features\family\presentation\pages\family_member_list_page.dart`
7. `D:\careid\CAREID_patient_app\lib\features\family\presentation\pages\family_dashboard_page.dart`
8. `D:\careid\CAREID_patient_app\lib\features\family\presentation\pages\shared_medical_records_page.dart`

### Note on `DemoPatientProfileStore.instance`
- Verified `DemoPatientProfileStore.loadFromBackend()` populates `_currentProfile.avatarAsset` dynamically from `GET /patients/me/full` (`map['photoUrl']`), defaulting to `''` (rendered as the neutral `Icons.person_outline_rounded` placeholder by `CareIDAvatarImage`). For test account `PhaseThreeA Synthetic54928981`, the account's own uploaded `photoUrl` on the backend is a CareID doctor-themed avatar image, which now renders consistently across Home, Profile, Records, and Family headers.

---

## Automated Checks (Post-Final-Edit)
- `flutter analyze`: **0 errors** on all modified files.
- `flutter test test/patient_p1_fixes_test.dart test/family_member_photo_test.dart test/subject_isolation_test.dart`: **14/14 PASSED** (`All tests passed!`).

---

## Evidence Screenshots (`D:\careid\audit_reports\evidence\patient_app_bugs_1_to_5\`)
- Launch & Home: `after_01_launch.png`
- Bug #1: `before_oncology_search.png`, `before_bug1_oncology_profile.png`, `before_bug1_oncology_profile_2.png`
- Bug #2 & #3: `before_bug2_bug3_med_info.png`, `before_bug2_bug3_med_info_2.png`
- Bug #4 (Before → After):
  - `before_bug4_medical_records.png` → `after_bug4_medical_records.png`
  - `after_bug4_dental_records.png`, `after_bug4_dental_detail.png`
  - `after_bug4_vision_records.png`, `after_bug4_vision_detail.png`
  - `after_bug4_family_choose.png` → `after_bug4_family_dashboard.png`
  - `before_bug4_shared_records.png`
- Bug #5: `after_bug5_invite_provider.png`

---

## Remaining Blockers
- **Bug #5 (Invite Provider):** Blocked because neither `backend` nor `CAREID_patient_app` implements a provider-invitation API endpoint or invitation sheet/screen (`home_page.dart` only displays a placeholder `SnackBar`).
