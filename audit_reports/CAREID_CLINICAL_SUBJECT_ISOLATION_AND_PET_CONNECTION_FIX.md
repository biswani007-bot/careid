# CareID — Clinical Subject Isolation & Pet Records Connection Fix Report

**Date:** 2026-12-13  
**Environment:** Local Docker Integration (`careid-local-integration`, `http://127.0.0.1:3001/api/v1`) + Physical Android (`0025565BN000479`) + Doctor Web (`http://localhost:5173`)

---

## 1. Screenshot Bug Root Cause
- **Status:** PASS (Reproduced, Root-Caused, Fixed, and Verified)
- **Root Cause 1 (Connectivity):** The installed Patient App (`com.example.care_id_doctor_app`) debug APK targets `http://127.0.0.1:3001/api/v1`. When `adb reverse tcp:3001 tcp:3001` was not active (e.g., cleared after ADB daemon restart or `--remove-all`), `127.0.0.1:3001` on the Android device hit local loopback with nothing listening (`Connection refused`), producing `"Unable to reach CareID server. Please check your connection and try again."`.
- **Root Cause 2 (UI Misrepresentation):** In `CAREID_patient_app/lib/features/pet/presentation/pages/pet_records_page.dart`, `COMPANIONS ON FILE` unconditionally rendered `_pets.length.toString().padLeft(2, '0')` (`00`) even when `_errorMessage != null` or `_isLoading == true`. Additionally, `_loadPets()` treated an empty `200` response (`res.isSuccess && res.data!.isEmpty`) as an error instead of the empty state.

## 2. Actual Failing API Request
- **Endpoint:** `GET http://127.0.0.1:3001/api/v1/pets` (`PetService.getPets()`)

## 3. HTTP Status and Error Classification
- **When `adb reverse` was absent / backend unreachable:** Client-side `SocketException` (`Connection refused`), HTTP status `0`, mapped by `ApiClient` to `"Unable to reach CareID server. Please check your connection and try again."` (or `"The connection to CareID was interrupted. Please tap Retry."`).
- **When `adb reverse tcp:3001 tcp:3001` was active and backend healthy:** `HTTP 200` returning the guardian-scoped pets (`Luna Vet E2E` + `Phase9 Barnaby`).

## 4. API URL Before and After
- **Patient App (`com.example.care_id_doctor_app`):** Built with `--debug --dart-define=API_BASE_URL=http://127.0.0.1:3001/api/v1` (before & after: `http://127.0.0.1:3001/api/v1`).
- **Doctor App (`com.careid.doctor`):** Built with `--release --dart-define=USE_LOCAL_BACKEND=true --dart-define=API_BASE_URL=http://127.0.0.1:3001/api/v1` (honoring `USE_LOCAL_BACKEND=true` in `ApiConstants` while keeping `https://careapi.vnvision.in/api/v1` enforced by default in `kReleaseMode`).

## 5. Pet Records Fix
- Updated `CAREID_patient_app/lib/features/pet/presentation/pages/pet_records_page.dart`:
  - Loading state renders `--` with `"Syncing with PostgreSQL DB"` (never `00`).
  - Network/API failure renders `--` with `"Connection unavailable"` and `"Retry Connection"` (never `00`).
  - `401` unauthorized renders `--` with `"Sign In Again"` action.
  - Successful response with `0` pets renders `00` and `"No Companion Animals Registered"`.
  - Successful response with pets renders actual count (`02`) and pet cards (`Luna Vet E2E`, `Phase9 Barnaby`).

## 6. Patient Subject-Isolation Audit
- **Status:** PASS
- `HealthRecordsService.getRecords`, `getDentalRecords`, `getVisionRecords`, and `getPatientPrescriptions` pass `recipientType=SELF` when `familyMemberId` is null and `recipientType=FAMILY_MEMBER&familyMemberId=...` when selected.
- **Fixes Applied:**
  - `RecordDetailData.fromBackendJson`, `fromOcrJobJson`, and `fromReferralJson` (`record_detail_data.dart`) now preserve `recipientType`, `familyMemberId`, `ownershipStatus`, and `isAmbiguousOwnership`.
  - `HealthRecordsService.getMyOcrUploads`, `getReferrals`, and `getFavoriteRecords` (`health_records_service.dart`) now pass `recipientType` (`SELF` or `FAMILY_MEMBER`) + optional `familyMemberId` and filter out mismatched subjects.
- **Live Verification:** `GET /api/v1/records?recipientType=SELF` for `+16505557863` returned `17` human records only, excluding `Luna Vet E2E` (`Annual Vet Wellness E2E`).

## 7. Family Member Isolation
- **Status:** PASS
- `ClinicalSubjectScopeService.resolveSubjectScope` verifies `familyMember.patientProfileId === patientProfileId` (`403` on mismatch, `404` if archived), and `SharedMedicalRecordsPage` clears `_memberRecords` on switch and filters by `familyMemberId`.

## 8. Pet Subject-Isolation Audit
- **Status:** PASS
- `PetProfilePage` (`CAREID_patient_app/lib/features/pet/presentation/pages/pet_profile_page.dart`) queries `GET /pets/:id`, `GET /records?recipientType=PET&petId=...`, and pet-filtered appointments (`fetchAppointmentsForPet(petId)`).
- `Medical` tab displays only `Luna Vet E2E` encounters (`Annual Vet Wellness E2E`), vaccinations, and appointments (`APT-20261212-1C56FD`).
- `Dental` and `Vision` tabs render truthful unavailable states (`Veterinary Dental Records Unavailable`, `Veterinary Vision Records Unavailable`) with zero fallback to guardian records.

## 9. Veterinary Doctor App Isolation
- **Status:** PASS
- `DoctorDashboardScreen`, `AppointmentsOverviewScreen`, `PatientDirectoryScreen`, and `PetRecordsScreen` use veterinary-only `PetService` endpoints (`/doctors/pets/directory`, `/doctors/pets/appointments`, `/doctors/pets/:petId`, `/doctors/pets/:petId/records`, `/doctors/pets/:petId/vaccinations`).
- **Fix Applied:** In `CAREID_doctor_app/lib/features/patients/patient_directory_screen.dart`, tapping `View History` (`Patient Records`) when `_isVet` is true now routes to `AppRoutes.petRecords` instead of human `AppRoutes.patientSummary`.

## 10. Doctor Web Isolation
- **Status:** PASS
- Verified on `http://localhost:5173` signed in as `Dr. Biswann Prhan` (`Veterinary Medicine`):
  - `/veterinary/dashboard`, `/veterinary/appointments`, `/veterinary/pets`, `/veterinary/owners` display only authorized veterinary animals (`Luna Vet E2E`, `Test`, `Rrrr`), `Annual Vet Wellness E2E`, and guardian contact info only (no guardian human medical history).
  - Direct navigation to human routes (`/patients`, `/dashboard`) is blocked by `403 Access Denied • Role Guard Barrier` (`Human Clinical Workspace Restricted`).

## 11. Backend Authorization Verification
- **Status:** PASS
- **Fixes Applied:**
  - `backend/src/modules/doctor/application/use-cases/doctor.service.ts`: Added `excludePet: true` to `exportPatientMedicalRecords` (`findPatientMedicalRecords` & `getPatientTimeline`).
  - `backend/src/modules/doctor/application/services/doctor-patient-access.service.ts`: Added `petId: null` to `getAuthorizedVaultRecordsForAppointment`.
  - `backend/src/modules/medical-record/application/use-cases/medical-record.service.ts`: Enforced exact `(familyMemberId, petId)` match in `exportRecordsPdf` single-record fallback; added `resolveAndAuthorizeEncounterRecord` (`checkPetRecordBoundary` + `verifyDoctorAccessToPatient`) to `addEncounterProcedure` and `addEncounterHemodynamics`.
  - `backend/src/modules/prescription/prescription.service.ts`: Blocked veterinarian roles (`VETERINARIAN`, `DOCTOR_VET`, `VET`) with `ForbiddenException` (`403`) in `getAllPrescriptions`.
  - `backend/src/modules/report/application/use-cases/report.service.ts`: Blocked veterinarian roles (`403`) in `exportReports`.
- **Live Checks:**
  - Patient token (`+16505557863`) calling `GET /api/v1/doctors/pets/directory` -> `403`.
  - Veterinarian token (`+918114794703`) calling `GET /api/v1/prescriptions` -> `403`.
  - Veterinarian token (`+918114794703`) calling `GET /api/v1/reports/export` -> `403`.

## 12. Files Changed
- `D:\careid\CAREID_patient_app\lib\features\pet\presentation\pages\pet_records_page.dart`
- `D:\careid\CAREID_patient_app\lib\features\records\presentation\models\record_detail_data.dart`
- `D:\careid\CAREID_patient_app\lib\features\records\data\health_records_service.dart`
- `D:\careid\CAREID_patient_app\test\pet_records_page_test.dart`
- `D:\careid\CAREID_patient_app\test\subject_isolation_test.dart`
- `D:\careid\CAREID_doctor_app\lib\features\patients\patient_directory_screen.dart`
- `D:\careid\backend\src\modules\doctor\application\use-cases\doctor.service.ts`
- `D:\careid\backend\src\modules\doctor\application\services\doctor-patient-access.service.ts`
- `D:\careid\backend\src\modules\medical-record\application\use-cases\medical-record.service.ts`
- `D:\careid\backend\src\modules\medical-record\tests\encounter.service.spec.ts`
- `D:\careid\backend\src\modules\prescription\prescription.service.ts`
- `D:\careid\backend\src\modules\report\application\use-cases\report.service.ts`

## 13. Tests Executed
- **Backend (`D:\careid\backend`):**
  - `npm run build` (`nest build`): **PASS**
  - `npx jest --testPathPatterns="pet|clinical-subject|medical-record|prescription"`: **14/17 passed** in initial parallel run (2 OOM worker crashes, 1 mock update needed); subsequent `--runInBand` runs of `pet-attachment-boundary.spec.ts` + `medical-record.controller.spec.ts` (**2/2 suites, 4/4 tests PASS**) and `encounter.service.spec.ts` (**1/1 suite, 3/3 tests PASS**).
- **Patient App (`D:\careid\CAREID_patient_app`):**
  - `flutter test test/pet_records_page_test.dart test/pet_profile_page_test.dart test/subject_isolation_test.dart`: **7/7 PASS**
- **Doctor App (`D:\careid\CAREID_doctor_app`):**
  - `flutter test test/veterinary_models_and_records_test.dart`: **2/2 PASS**
- **Doctor Web (`D:\careid\doctor_web`):**
  - `npm run build` (`tsc -b && vite build`): **PASS**

## 14. Physical Android Screenshots (Scratch & Browser Evidence)
- Reproduced error state (`00` before fix): `C:\Users\biswa\.gemini\antigravity\brain\5ca46284-2234-4c89-8f0e-ee56051cd926\scratch\repro_pets.png`
- Fixed error state (`--` + `Connection unavailable` when backend stopped): `C:\Users\biswa\.gemini\antigravity\brain\5ca46284-2234-4c89-8f0e-ee56051cd926\scratch\p0_patient_pets2.png`
- Fixed connected Patient App Pet Records (`02` + `Luna Vet E2E` + `Phase9 Barnaby`): `C:\Users\biswa\.gemini\antigravity\brain\5ca46284-2234-4c89-8f0e-ee56051cd926\scratch\p0_patient_pets_fixed.png`
- Doctor App `View History` -> `PetRecordsScreen` (`Luna Vet E2E`, `Annual Vet Wellness E2E`): `C:\Users\biswa\.gemini\antigravity\brain\5ca46284-2234-4c89-8f0e-ee56051cd926\scratch\doctor_luna_pet_records.png`
- Doctor Web latest screenshot: `C:\Users\biswa\.gemini\antigravity\brain\5ca46284-2234-4c89-8f0e-ee56051cd926\browser_evidence\77f5f457-1e8a-405d-87a0-23b7ee56051cd926\final_step_15.png`

## 15. PostgreSQL Baseline and Final Counts
| Table | Baseline | Final |
|---|---:|---:|
| `patient_profiles` | 690 | 690 |
| `family_members` | 458 | 458 |
| `pets` | 14 | 14 |
| `medical_records` | 211 | 211 |
| `pet_clinical_records` | 2 | 2 |
| `appointments` | 108 | 108 |
| `pet_vaccinations` | 32 | 32 |

## 16. Authentication Regression Results
- **Status:** PASS — OTP `123456` authentication for Patient (`+16505557863`) and Veterinarian (`+918114794703`) works unchanged; no auth controllers, OTP generation, JWT, or login UI were modified.

## 17. Remaining Issues
- **None** for the scoped P0 Pet Records connection and clinical subject-isolation requirements. Note that physical Android localhost testing requires `adb -s 0025565BN000479 reverse tcp:3001 tcp:3001` whenever the ADB daemon restarts.
