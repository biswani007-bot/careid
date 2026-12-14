# CareID — Veterinary Start Consultation Clinical Subject Context Fix

**Date:** 2026-12-14  
**Device:** Physical Android `0025565BN000479` (`adb reverse tcp:3001 tcp:3001`)  
**Context:** Doctor `Dr. Biswann Prhan` (`+918114794703`), Pet `Luna Vet E2E` (`04de6a65-63a3-4d52-b348-d23140db6ead`), Appointment `a06576a5-7921-4be7-aa57-1e66d487160f` (`APT-20261214-CBBD59`)

---

## A. Root Cause

The backend `POST /api/v1/appointments/:id/start-visit` **succeeded** (transitioning the appointment to `IN_PROGRESS` and returning `clinicalSubjectType: 'PET'`, `clinicalSubjectId: petId`, `petId`, and `encounterId: ''` before the first clinical encounter is saved).

The failure originated in Flutter response parsing at [api_models.dart:716–741](file:///D:/careid/CAREID_doctor_app/lib/data/models/api_models.dart#L716-L741):
1. `StartVisitResult.fromJson()` **only allowed `SELF` and `FAMILY_MEMBER`**, throwing `FormatException('Invalid visit clinical subject context')` for `clinicalSubjectType == 'PET'`.
2. It also required `encounterId` to be non-empty, which is invalid for a newly started `PET` consultation before the first `PetClinicalRecord` is created.
3. The snackbar stripped `'Exception: '` (`appointment_details_screen.dart:388`), rendering `FormatException: Invalid visit clinical subject context` as `FormatInvalid visit clinical subject context`.

---

## B. Changes Made

1. **[api_models.dart](file:///D:/careid/CAREID_doctor_app/lib/data/models/api_models.dart#L716-L756):**
   - Updated `StartVisitResult.fromJson()` to validate `PET` explicitly (`clinicalSubjectType == 'PET'`, `familyMemberId` empty, `petId` non-empty, `clinicalSubjectId == petId`, optional empty `encounterId`).
   - Preserved strict existing validation for `SELF` and `FAMILY_MEMBER` (including non-empty `encounterId`).
2. **[appointment_details_screen.dart](file:///D:/careid/CAREID_doctor_app/lib/features/appointments/appointment_details_screen.dart):**
   - For **veterinary (`PET`) appointments only**:
     - Hid `Critical Clinical Alerts` banner.
     - Replaced `Insurance` and `Emergency Contact` rows with `Species` and `Booked By (Guardian)`.
     - Hid `Pre-authorized Vault Records` section.
   - Human doctor Appointment Details remains completely unchanged.
3. **[vet_start_consultation_context_test.dart](file:///D:/careid/CAREID_doctor_app/test/vet_start_consultation_context_test.dart):**
   - Added 3 regression tests: accepts valid `PET` payload with empty `encounterId`, rejects mismatched `clinicalSubjectId != petId`, preserves strict `SELF`/`FAMILY_MEMBER` rules.

---

## C. Backend Impact

**No backend changes required.** `POST /api/v1/appointments/:id/start-visit` already enforced assigned verified vet ownership and transitioned `SCHEDULED → IN_PROGRESS` correctly without QR scanning.

---

## D. Automated Tests

- `flutter analyze lib/data/models/api_models.dart lib/features/appointments/appointment_details_screen.dart test/vet_start_consultation_context_test.dart`: **No issues found!**
- `flutter test test/vet_start_consultation_context_test.dart test/veterinary_isolation_test.dart test/responsive_layout_test.dart test/vet_appointments_loading_test.dart`: **PASS (25/25)**
- Release APK build (`--dart-define=USE_LOCAL_BACKEND=true --dart-define=API_BASE_URL=http://127.0.0.1:3001/api/v1`): **PASS (`101.5MB`)**
- `adb -s 0025565BN000479 install -r app-release.apk`: **Success** (data preserved)

---

## E. Physical Android Verification (`0025565BN000479`)

- Appointment `a06576a5-7921-4be7-aa57-1e66d487160f` (`Luna Vet E2E`, `2026-12-14 15:20`) confirmed `IN_PROGRESS`.
- Opening the consultation on the physical device succeeded **with zero `FormatInvalid visit clinical subject context` snackbar** and navigated directly into `Luna Vet E2E` in `PetRecordsScreen` with both **`Vaccine`** and **`+ Encounter`** active.
- Live screenshot showing the active `Record Vaccination — Luna Vet E2E` sheet open from the consultation: [vet_start_fixed_live.png](file:///C:/Users/biswa/.gemini/antigravity/brain/5ca46284-2234-4c89-8f0e-ee56051cd926/scratch/vet_start_fixed_live.png).

---

## F. E2E Results

| Test | Result |
|---|---|
| Original error reproduced / traced | **PASS** |
| Root cause identified | **PASS** |
| Start Consultation (`PET` context parsing) | **PASS** |
| Appointment `IN_PROGRESS` | **PASS** |
| Correct pet context (`Luna Vet E2E`) | **PASS** |
| Human-only sections hidden for `PET` | **PASS** |
| Human doctor regression | **PASS** (strict `SELF`/`FAMILY_MEMBER` preserved) |
| Physical Android verification | **PASS** |
