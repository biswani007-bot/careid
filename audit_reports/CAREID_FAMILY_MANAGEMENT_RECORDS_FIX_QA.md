# CareID Patient App — Family Management UI & Family Records Fix QA Report

**Date:** 2026-12-18  
**Project:** `D:\careid\CAREID_patient_app`  
**Production API:** `https://careapi.vnvision.in/api/v1`  
**Device:** `0025565BN000479` (`com.example.care_id_doctor_app`)

---

## 1. Root Causes Identified

1. **Duplicate Plus Icon (`+ + Add Family Member`):** `FamilyMemberListPage` used `ElevatedButton.icon(icon: Icon(Icons.add_rounded), label: Text('+ Add Family Member'))`, rendering both the Material `+` icon and a literal `+ ` prefix.
2. **Visible `Insurance — UNVERIFIED` Row:** `FamilyMemberListPage._buildMemberCard` rendered an `Insurance` status bento row displaying `verificationStatus` (`UNVERIFIED`) on every member card.
3. **Selected Family Member Ignored & Guardian Leakage Risk in `SharedMedicalRecordsPage`:**
   - `SharedMedicalRecordsPage` did not read `familyMemberId` / `id` from `ModalRoute.of(context)?.settings.arguments`, so `_loadMembers()` always defaulted `_selectedMemberIndex` to `0` regardless of which dependent profile opened it.
   - `_fetchRecordsForSelectedMember()` used `r.familyMemberId == null || r.familyMemberId == memberId`, which would allow guardian records (`familyMemberId == null`) to pass client-side filtering if ever returned.
   - Category filters were hardcoded to `Lab Reports / Prescriptions / Imaging / Clinical Reports` instead of `All Records / Medical / Vision / Dental`, and stable-ID deduplication across published records, prescriptions, and OCR jobs was missing.

---

## 2. Modified Files (`D:\careid\CAREID_patient_app`)

1. `lib/features/family/presentation/pages/family_member_list_page.dart`:
   - Removed the `Insurance` bento row from `_buildMemberCard` while preserving member name, relationship, `Verified` badge, `Health Card Status`, `Consent Status`, `View Details`, `Edit`, `Share`, and `Delete`.
   - Changed button label from `'+ Add Family Member'` to `'Add Family Member'` so `ElevatedButton.icon` displays `+ Add Family Member` with a single plus icon.
2. `lib/features/family/presentation/pages/shared_medical_records_page.dart`:
   - Added `didChangeDependencies()` route argument parsing (`familyMemberId` / `id` / `memberName`) and `_applySelectedMemberFromRoute()` so the selected dependent is always active.
   - Enforced strict `r.familyMemberId == memberId` ownership filtering (removed `r.familyMemberId == null` fallback), added `getMyOcrUploads(familyMemberId: memberId)`, and added `_dedupeAndFilterMemberRecords` using stable backend IDs (`id`, `ocrJobId`, attachment IDs) while excluding deleted records and `PET` records.
   - Replaced `_filters` with `['All Records', 'Medical', 'Vision', 'Dental']` and updated `_matchesCategoryFilter(r)` accordingly.
   - Added `initialFamilyMemberId`, `testMembers`, and `testRecordsByMemberId` optional constructor parameters for deterministic widget testing.
3. `test/family_management_records_fix_test.dart` (new):
   - Added 11-point regression tests covering hidden `Insurance`/`UNVERIFIED` row, single plus icon on `Add Family Member`, selected dependent ID routing, Member A vs Member B isolation, guardian non-leakage, `All Records`/`Medical`/`Vision`/`Dental` filters, deduplication, deleted-record exclusion, empty state, `Records` bottom nav highlight (`currentIndex: 1`), and responsive layouts (`360dp`, `393dp`, `412dp`).

---

## 3. Verification Results

- **`flutter analyze lib/`:** `0` errors (`627` pre-existing warnings/infos).
- **Widget Tests (`flutter test test/family_management_records_fix_test.dart test/family_management_navigation_test.dart test/records_management_fixes_test.dart`):** `18/18` passed.
- **Local Backend Family Isolation Test (`scratch/family_isolation_test.js` against `http://localhost:3001/api/v1`):** `FAMILY_BACKEND_ISOLATION_PASSED` (verified `GET /records?familyMemberId=...&recipientType=FAMILY_MEMBER` enforces `consent_records` `403` when missing, isolates Member A vs Member B vs Guardian `SELF` records, and rejects cross-patient access with `403`).

---

## 4. Production Release APK & Device Installation

- **Build Command:** `flutter build apk --release --target-platform android-arm64 --dart-define=USE_LOCAL_BACKEND=false` (`178.4s`, `51.5MB`)
- **APK Path:** `D:\careid\CAREID_patient_app\build\app\outputs\flutter-apk\app-release.apk` (also copied to `D:\careid\release_builds\patient_app\CareID_Patient_ARM64_Release.apk`)
- **APK Size:** `53,955,549` bytes
- **APK SHA-256:** `52399427D04E17368B56B99140FBF996DDDF4389A4BE5C42F280CE3F681BEDC2`
- **Verification:** `HAS_ARM64_LIBAPP=True`, `HAS_PROD_API=True` (`https://careapi.vnvision.in/api/v1`), `HAS_LOCAL_API=False`
- **Device Installation (`0025565BN000479`):** `adb -s 0025565BN000479 install -r` succeeded (`Performing Streamed Install` / `Success`, app data preserved).
- **Launch Verification:** `com.example.care_id_doctor_app/.MainActivity` launched cleanly (`mCurrentFocus=Window{ca0968c u0 com.example.care_id_doctor_app/com.example.care_id_doctor_app.MainActivity}`); screenshot saved to `D:\careid\audit_reports\patient_family_records_fix_launch.png` (`5,587,096` bytes).

---

## 5. Remaining Blockers / Pending Manual QA

- Interactive authenticated verification of the live Family Members List and dependent-specific Medical/Vision/Dental records on device `0025565BN000479` awaits manual Patient OTP sign-in.
