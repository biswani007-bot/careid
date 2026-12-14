# CareID — Veterinary QR Scan Profile & Pet Record Isolation E2E Report

**Date:** 2026-12-13  
**Environment:** Local Docker Integration (`careid-local-integration`, `http://127.0.0.1:3001/api/v1`, PostgreSQL `careid_integration_db`)  
**Physical Android Device:** `0025565BN000479` (`adb reverse tcp:3001 tcp:3001`)

---

## 1. Root Cause of Incorrect Labels
In `QrVerificationSuccessScreen` and `qr_processing_screen.dart`, the initial Pet QR verification flow reused the human `Patient` model and the human quick-info grid without branching the two info tile labels (`Blood Group` and `Patient Age`). In addition, `QrVerifiedPetSummaryDto` and `verifyPetIdentityQrPayload()` did not return the pet's `weight` field.

## 2. Exact Modified Files

### Backend (`D:\careid\backend`)
- [`qr-response.dto.ts`](file:///D:/careid/backend/src/modules/qr/presentation/dto/qr-response.dto.ts): Added `weight?: number | null;` to `QrVerifiedPetSummaryDto`.
- [`qr.service.ts`](file:///D:/careid/backend/src/modules/qr/application/use-cases/qr.service.ts): Added `weight: pet.weight ?? null` to the `POST /qr/verify` pet summary response and `'weight'` to `disclosedFields`.
- [`pet.repository.interface.ts`](file:///D:/careid/backend/src/modules/pet/domain/repositories/pet.repository.interface.ts): Added `PetDocumentAttachmentRecord`, `PetDocumentRecord`, and `getPetDocuments?(petId, category?)`.
- [`pet.repository.ts`](file:///D:/careid/backend/src/modules/pet/infrastructure/database/pet.repository.ts): Implemented `getPetDocuments(petId, category?)` querying `medicalRecord` strictly scoped to `{ petId, isDeleted: false }` (using `storageUrl` on `MedicalAttachment`), classifying records into `MEDICAL`, `DENTAL`, or `VISION`.
- [`pet.service.ts`](file:///D:/careid/backend/src/modules/pet/application/use-cases/pet.service.ts): Implemented `getPetDocuments(petId, userId, roles, category?)` protected by `this.verifyPetAccess(pet, userId, roles)`.
- [`doctor-pet.controller.ts`](file:///D:/careid/backend/src/modules/pet/presentation/controllers/doctor-pet.controller.ts): Added `GET /api/v1/doctors/pets/:petId/documents` (`@Roles('DOCTOR', 'VETERINARIAN', 'DOCTOR_VET', 'ADMIN', 'SUPER_ADMIN')`, optional `?category=ALL|MEDICAL|DENTAL|VISION`).
- Rebuilt and restarted `careid-integration-backend` (`docker compose -f D:\careid\docker-compose.integration.yml up -d --build backend`).

### Doctor App (`D:\careid\CAREID_doctor_app`)
- [`api_constants.dart`](file:///D:/careid/CAREID_doctor_app/lib/core/constants/api_constants.dart): Added `doctorPetDocuments(petId)`.
- [`clinical_models.dart`](file:///D:/careid/CAREID_doctor_app/lib/data/models/clinical_models.dart): Added optional `double? weightKg` to `Patient` and `copyWith`.
- [`careid_api_services.dart`](file:///D:/careid/CAREID_doctor_app/lib/data/services/careid_api_services.dart): Added `PetService.getPetDocuments(petId, {category})`.
- [`qr_processing_screen.dart`](file:///D:/careid/CAREID_doctor_app/lib/features/qr_scan/qr_processing_screen.dart): Parses `weight` / `weightKg` from `POST /qr/verify` into `Patient.weightKg`.
- [`qr_verification_success_screen.dart`](file:///D:/careid/CAREID_doctor_app/lib/features/qr_scan/qr_verification_success_screen.dart):
  - For pets (`clinicalSubjectType == 'PET'`), renders **`Species`** (title-cased from backend) and **`Weight`** (`X kg` or `Not recorded` when missing) instead of `Blood Group` and `Patient Age`.
  - Human QR success labels (`Blood Group`, `Patient Age`, `Open Patient Profile`) remain unchanged.
  - `View Profile` passes `{ 'petId': patient.id, 'patient': patient, 'source': 'qr_scan', 'lockedToPet': true }` to `AppRoutes.petRecords`.
- [`pet_records_screen.dart`](file:///D:/careid/CAREID_doctor_app/lib/features/medical_records/pet_records_screen.dart):
  - Added **QR-locked mode** (`_lockedToPet`): skips directory fetching, calls only `getPetById(initialPetId)`, hides horizontal pet selector chips, shows an access-denied state (`_accessDenied` with lock icon) instead of falling back to another pet if authorization fails.
  - In QR-locked mode, renders the 3 categories: **`Medical` | `Dental` | `Vision`**, merging `PetService().getPetDocuments(petId)` into the corresponding category while keeping encounters & vaccinations under `Medical` and showing truthful empty states (`No dental records available for this pet.`, `No vision records available for this pet.`, `No medical records available for this pet.`).
  - General **Pet Patients** directory (`lockedToPet == false`) retains pet selector chips and full directory behavior unchanged.
- [`pet_qr_verification_test.dart`](file:///D:/careid/CAREID_doctor_app/test/pet_qr_verification_test.dart): Added regression tests for Pet QR (`Species` / `Weight`), missing weight (`Not recorded`), and Human QR (`Blood Group` / `Patient Age`).

---

## 3. Verification Results

| Check | Status | Details |
|---|---|---|
| Backend `npm run build` | PASS | Exited with code `0` |
| Backend Jest (`src/modules/qr/tests/pet-qr.spec.ts`) | PASS | 1/1 suite, 3/3 tests passed |
| Live API: `POST /qr/verify` (Vet + Luna QR) | PASS | `200`, includes `weight: 24.5`, `species: "DOG"`, `breed: "Golden Retriever"`, `gender: "MALE"` |
| Live API: `GET /doctors/pets/:lunaId/documents?category=ALL/MEDICAL/DENTAL/VISION` | PASS | `200` for authorized vet (`Dr. Biswann Prhan`) |
| Live API: `GET /doctors/pets/:barnabyId/documents` (Vet) | PASS | `403 ForbiddenException` (`No authorized veterinary care relationship`) |
| Live API: `GET /doctors/pets/:lunaId/documents` (Human Doc `+16505550003`) | PASS | `403` |
| Live API: `GET /doctors/pets/:lunaId/documents` (Unassigned Vet `+14155550199`) | PASS | `403` |
| Doctor App `flutter test test/pet_qr_verification_test.dart` | PASS | 3/3 tests passed (Pet QR Species/Weight, missing weight `Not recorded`, Human QR unchanged) |
| Doctor App `flutter analyze pet_records_screen.dart` | PASS | `No issues found!` |
| Doctor App Release APK (`USE_LOCAL_BACKEND=true`, `http://127.0.0.1:3001/api/v1`) | PASS | Built (`101.4MB`) & installed via `adb -s 0025565BN000479 install -r` |
| Physical Android: Vet Dashboard (`Dr. Biswann Prhan`) | PASS | Screenshot captured (`doctor_now.png`): `PET APPOINTMENTS 4`, `PET PATIENTS 3`, `CRITICAL 0`, no Treatment Offers |
| Physical Android: Vet + Human QR rejection | PASS | Screenshot captured (`doctor_pets_dir.png`): `"Human Patient QR — This QR code belongs to a human patient."` |
| Physical Android: General Pet Patients directory | PASS | Screenshot captured (`doctor_pet_list.png`): pet selector chips (`Luna Vet E2E (DOG)`, `Test (BIRD)`, `Rrrr (DOG)`) preserved |
| Physical Android: QR-Locked Luna Profile | PASS | Screenshot captured (`doctor_pet_dental.png`): pet selector chips hidden, shows only `Luna Vet E2E`, `Weight: 24.5 kg`, `Guardian: PhaseThreeA Synthetic54928981`, `Medical \| Dental \| Vision` chips, `Annual Vet Wellness E2E` |
| Physical Android: Live Patient App Upload Sync (Medical/Dental/Vision) | NOT TESTED | Backend `GET /doctors/pets/:petId/documents` & Doctor App integration are implemented and verified live; uploading new fictional Dental/Vision documents via Patient App UI and verifying sync in Doctor App remains to be performed manually so existing records are untouched |
| Physical Android: Human Doctor Regression UI | NOT TESTED | Verified via widget test (`Human QR keeps Blood Group and Patient Age labels unchanged`); live device login as human doctor not performed to preserve current vet session |

## 4. Known Unsupported Functionality
- **Veterinary Prescriptions:** No dedicated veterinary prescription backend contract exists; `PetRecordsScreen` continues displaying the truthful unavailable card (`"Dedicated veterinary prescriptions are not yet supported by the CareID backend. Review documented treatment plans in the clinical encounters above."`).
