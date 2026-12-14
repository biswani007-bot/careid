# CareID — Phase 10: Unique Pet QR Code & Veterinary Clinical Access E2E Report

**Date:** 2026-12-13  
**Environment:** Local Docker Integration (`careid-local-integration`, `http://127.0.0.1:3001/api/v1`, PostgreSQL `careid_integration_db`)  
**Physical Android Device:** `0025565BN000479` (`adb reverse tcp:3001 tcp:3001`)

---

## 1. Summary of Changes

### Database & Prisma
- Updated [`schema.prisma`](file:///D:/careid/backend/prisma/schema.prisma):
  - Added `PET_IDENTITY` to `enum QrEntityType`.
  - Added `petId String? @map("pet_id")`, `pet Pet?`, and `@@index([petId])` to `model QrCode`.
  - Added `qrCodes QrCode[]` to `model Pet`.
- Applied additive PostgreSQL DDL to `careid-integration-postgres` (`ALTER TYPE "QrEntityType" ADD VALUE IF NOT EXISTS 'PET_IDENTITY'`, `ALTER TABLE qr_codes ADD COLUMN IF NOT EXISTS pet_id TEXT REFERENCES pets(id) ON DELETE CASCADE`, `CREATE INDEX IF NOT EXISTS qr_codes_pet_id_idx ON qr_codes(pet_id)`).
- Regenerated Prisma Client v7.10.1.

### Backend (`D:\careid\backend`)
- [`qr-crypto.util.ts`](file:///D:/careid/backend/src/modules/qr/infrastructure/security/qr-crypto.util.ts): Added `PET_QR_PREFIX = 'CAREID-PET-QR-V1:'`, `buildPetQrPayload()`, and `PET_V1` parsing in `parseVerifyQrInput()`.
- [`qr.entity.ts`](file:///D:/careid/backend/src/modules/qr/domain/entities/qr.entity.ts), [`qr.repository.interface.ts`](file:///D:/careid/backend/src/modules/qr/domain/repositories/qr.repository.interface.ts), [`qr.repository.ts`](file:///D:/careid/backend/src/modules/qr/infrastructure/database/qr.repository.ts): Added `PetIdentityEntity`, `findPetById()`, `findActivePetQr()`, `findLatestPetQr()`, and `hasVeterinaryPetAccess()` (matching `PetRepository` authorization rules across `pets`, `doctor_profiles`, `pet_clinical_records`, and `appointments`).
- [`qr-identity.dto.ts`](file:///D:/careid/backend/src/modules/qr/presentation/dto/qr-identity.dto.ts) & [`qr-response.dto.ts`](file:///D:/careid/backend/src/modules/qr/presentation/dto/qr-response.dto.ts): Added `PET_IDENTITY_QR`, `CAREID-PET-QR-V1`, `clinicalSubjectType: 'PET'`, `petId`, `petSpecies`, `petBreed`, and `QrVerifiedPetSummaryDto`.
- [`qr-identity.service.ts`](file:///D:/careid/backend/src/modules/qr/application/use-cases/qr-identity.service.ts) & [`qr.controller.ts`](file:///D:/careid/backend/src/modules/qr/presentation/controllers/qr.controller.ts): Added `GET /api/v1/qr/pets/:petId` (`@Roles('PATIENT')`) -> `getOrEnsurePetIdentityQr()` with owner verification and idempotent active-token decryption so each pet retains a stable QR payload across requests.
- [`qr.service.ts`](file:///D:/careid/backend/src/modules/qr/application/use-cases/qr.service.ts): Updated `verifyCallerEligibility()` and `verifyQrPayload()` to support `PET_V1` verification while enforcing strict human/veterinary isolation:
  - Authorized Vet + Authorized Pet QR -> `200`, `clinicalSubjectType: 'PET'`, `pet` summary, `clinicalAccess.granted: true`.
  - Unassigned Vet + Pet QR -> `403` (`VET_CLINICAL_ACCESS_DENIED`).
  - Human Doctor + Pet QR -> `403` (`VET_PATIENT_QR_FORBIDDEN`: `"This QR code belongs to a veterinary patient."`).
  - Veterinarian + Human QR -> `403` (`HUMAN_PATIENT_QR_FORBIDDEN`: `"This QR code belongs to a human patient."`).
- Rebuilt `careid-integration-backend` Docker image and restarted container (`healthy`, `/api/v1/health` 200, `/api/v1/ready` 200 `database: connected`).

### Patient App (`D:\careid\CAREID_patient_app`)
- [`qr_service.dart`](file:///D:/careid/CAREID_patient_app/lib/features/qr/data/qr_service.dart): Added `getPetQr(String petId)` calling `GET /qr/pets/:petId`.
- [`pet_profile_page.dart`](file:///D:/careid/CAREID_patient_app/lib/features/pet/presentation/pages/pet_profile_page.dart): Added `Pet QR` button (`Key('pet_qr_button')`) and CareID-styled QR modal (`QrImageView`, `Key('pet_dialog_qr_image')`).

### Doctor App (`D:\careid\CAREID_doctor_app`)
- [`api_models.dart`](file:///D:/careid/CAREID_doctor_app/lib/data/models/api_models.dart): Added `pet`, `petId`, and `isPet` to `QrVerificationResult`.
- [`qr_processing_screen.dart`](file:///D:/careid/CAREID_doctor_app/lib/features/qr_scan/qr_processing_screen.dart): Added `CAREID-PET-QR-V1:` parsing, `VET_PATIENT_QR_FORBIDDEN` / `HUMAN_PATIENT_QR_FORBIDDEN` / `VET_CLINICAL_ACCESS_DENIED` error mapping, and `PET` subject resolution without human patient lookup.
- [`qr_verification_success_screen.dart`](file:///D:/careid/CAREID_doctor_app/lib/features/qr_scan/qr_verification_success_screen.dart): Displays **Pet Identified**, pet name, species/breed, `VETERINARY PATIENT` badge, guardian name, and **View Profile** button navigating to `AppRoutes.petRecords` with `{'petId': patient.id, 'patient': patient}`.
- [`pet_records_screen.dart`](file:///D:/careid/CAREID_doctor_app/lib/features/medical_records/pet_records_screen.dart): Added a truthful **Veterinary Prescriptions** unavailable card (`Key('veterinary_prescriptions_unavailable_card')`) explaining that dedicated veterinary prescriptions are not yet supported by the backend and directing clinicians to encounter treatment plans.

### Doctor Web (`D:\careid\doctor_web`)
- Checked for `qr/verify`, `CAREID-QR-V1`, and `CAREID-PET-QR-V1` references: none exist; existing veterinary chart routes remain unaffected.

---

## 2. Automated Test & Build Results

| Check | Result | Scope |
|---|---|---|
| Backend Nest Build (`npm run build`) | PASS | Full backend |
| Backend QR Jest Suites (`npx jest src/modules/qr/tests --no-coverage`) | PASS (4/4 suites, 43/43 tests) | `pet-qr.spec.ts`, `qr.service.spec.ts`, `qr-public-web.spec.ts`, `qr-identity.spec.ts` |
| Patient App `flutter analyze` | PASS (0 issues) | `pet_profile_page.dart`, `qr_service.dart` |
| Patient App Widget Test (`flutter test test/pet_qr_profile_test.dart`) | PASS (1/1) | `PetProfilePage` `Pet QR` button & QR modal |
| Doctor App `flutter analyze` | PASS (0 issues) | `api_models.dart`, `qr_processing_screen.dart`, `qr_verification_success_screen.dart`, `pet_records_screen.dart` |
| Doctor App Widget Test (`flutter test test/pet_qr_verification_test.dart`) | PASS (1/1) | `QrVerificationSuccessScreen` `Pet Identified` & `View Profile` |
| Patient App Debug APK (`http://127.0.0.1:3001/api/v1`) | BUILT & INSTALLED | `adb -s 0025565BN000479 install -r` (`Success`) |
| Doctor App Release APK (`USE_LOCAL_BACKEND=true`, `http://127.0.0.1:3001/api/v1`) | BUILT & INSTALLED | `adb -s 0025565BN000479 install -r` (`Success`) |

---

## 3. Live Local API E2E Verification (`http://127.0.0.1:3001/api/v1`)

Verified against `careid-integration-backend` + `careid-integration-postgres`:
1. **Patient Login (`+16505557863`, OTP `123456`) & Pet QR Generation:**
   - `GET /qr/pets/04de6a65-63a3-4d52-b348-d23140db6ead` (`Luna Vet E2E`) -> `200`, `CAREID-PET-QR-V1:...`
   - Repeated `GET /qr/pets/04de6a65-63a3-4d52-b348-d23140db6ead` -> identical payload (`stable: true`)
   - `GET /qr/pets/8d8e50fe-95f1-4e4b-b8fb-9bdc876217b8` (`Phase9 Barnaby`) -> distinct `CAREID-PET-QR-V1:...` payload
2. **Authorized Vet (`+918114794703`, Dr. Biswann Prhan) + Luna QR:**
   - `POST /qr/verify` -> `200`, `isValid: true`, `clinicalSubjectType: 'PET'`, `pet.name: 'Luna Vet E2E'`, `clinicalAccess.granted: true`
3. **Veterinarian + Human QR (`CAREID-QR-V1:...`):**
   - `POST /qr/verify` -> `403`, `code: 'HUMAN_PATIENT_QR_FORBIDDEN'`, `"This QR code belongs to a human patient."`
4. **Human Doctor (`+16505550003`, Dr. Sarah Jenkins, MD) + Luna QR:**
   - `POST /qr/verify` -> `403`, `code: 'VET_PATIENT_QR_FORBIDDEN'`, `"This QR code belongs to a veterinary patient."`
5. **Unassigned Vet (`+14155550199`, Dr. Elena Vet Test) + Luna QR:**
   - `POST /qr/verify` -> `403`, access denied.
6. **Tampered Pet QR (`CAREID-PET-QR-V1:TamperedInvalidToken1234567890`):**
   - `POST /qr/verify` -> `200`, `isValid: false`, `errorCode: 'QR_INVALID'`.

---

## 4. Physical Android Device Status (`0025565BN000479`)

- Both updated APKs (`com.example.care_id_doctor_app` and `com.careid.doctor`) are installed on `0025565BN000479` with `adb reverse tcp:3001 tcp:3001` configured.
- **Blocked on interactive device unlock:** `0025565BN000479` is currently at the Android lock screen (`"Enter your PIN"`), so interactive UI navigation and live rear-camera QR scanning on the physical device require the user to unlock the device and scan the Pet QR in the Doctor App.
