# CareID — Veterinary Appointment, Consultation & Immunization Workflow Re-Audit

**Date:** 2026-12-14  
**Mode:** STRICT READ-ONLY AUDIT (no source code, schema, database, API, or APK changes)  
**Baseline:** [CAREID_VET_APPOINTMENT_CONSULTATION_WORKFLOW_AUDIT.md](file:///D:/careid/audit_reports/CAREID_VET_APPOINTMENT_CONSULTATION_WORKFLOW_AUDIT.md)  
**Scope:** `D:\careid\backend`, `D:\careid\CAREID_doctor_app`, `D:\careid\doctor_web`, `D:\careid\CAREID_patient_app`

---

## 1. Executive Summary

Independent re-verification confirms two distinct maturity levels across CareID's veterinary workflows:

1. **Appointment → Consultation → Encounter → Completion Lifecycle (`PARTIAL / BLOCKED`):**
   - Listing (`GET /doctors/pets/appointments`) and standalone clinical encounter creation (`POST /doctors/pets/:petId/records`) work across Backend, Doctor App, and Doctor Web without requiring QR scanning.
   - **Start Consultation**, **Encounter-to-Appointment linkage**, and **Complete Consultation** are **missing/blocked** across Backend, Doctor App, and Doctor Web. Backend guards explicitly reject `petId` appointments on `start-visit`, `complete-consultation`, and `PUT/PATCH /appointments/:id/status` (`IN_PROGRESS`/`COMPLETED`).
2. **Immunization / Vaccination Workflow (`PARTIAL — ASYMMETRIC`):**
   - **Backend** already has a structured `PetVaccination` Prisma model and both `POST` and `GET` endpoints for vets (`POST/GET /doctors/pets/:petId/vaccinations`) and owners (`POST/GET /pets/:id/vaccinations`), **independent of appointments**.
   - **Doctor Web** supports **both creating and viewing** structured vaccination records, but does **not** display uploaded vaccination documents.
   - **Doctor Flutter App** supports **viewing** structured vaccination records and uploaded vaccination documents, but has **NO vaccination creation UI or `POST` service method**.
   - **Patient App** displays **both** structured `PetVaccination` records (`Vaccinations` section) and uploaded certificates (`Vaccination Certificates` section) cleanly separated under the **Vaccination** tab.
   - **Data-integrity gaps:** `PetVaccination` has no `dose`, no `appointmentId`, no `clinicalRecordId`/`encounterId`, no `doctorId` FK (uses free-text `veterinarian` falling back to raw `userId`), no `updatedAt`, no update endpoint, no duplicate guard, and no author/source provenance distinguishing owner-entered vs. vet-administered records.

---

## 2. Appointment Workflow Status

| Feature | Doctor App | Doctor Web | Backend |
|---|---|---|---|
| Appointment Listing | `PARTIAL` (`limit: 50`, no pagination loop) | `PARTIAL` (`limit=20`, no status/search filter) | `IMPLEMENTED` (`GET /doctors/pets/appointments`) |
| Appointment Details | `MISSING` (skips `AppointmentDetailsScreen` to `PetRecordsScreen`) | `MISSING` (links directly to `/veterinary/pets?petId=...`) | `IMPLEMENTED` (`GET /appointments/:id`) |
| Start Consultation | `MISSING` (`_handleStartVisit()` throws for `pet != null`) | `MISSING` (no button or service call) | `BROKEN` (blocked at `appointment.service.ts:2827`) |
| Clinical Encounter Creation | `IMPLEMENTED` (`+ Encounter` → `POST /doctors/pets/:petId/records`) | `IMPLEMENTED` (modal → `POST /doctors/pets/:petId/records`) | `IMPLEMENTED` (`POST /doctors/pets/:petId/records`) |
| Encounter-Appointment Link | `MISSING` (`appointmentId` not passed) | `MISSING` (`appointmentId` not passed) | `MISSING` (`PetClinicalRecord` has no `appointmentId`) |
| Complete Consultation | `MISSING` | `MISSING` | `BROKEN` (blocked at `appointment.service.ts:2794`) |
| Appointment Completion | `PARTIAL` (tab exists, single-date & first 50 only) | `PARTIAL` (raw status text; no Completed tab) | `BROKEN` (`status` endpoint blocks `COMPLETED` at `1819-1821`) |

---

## 3. Immunization Workflow Status

| Feature | Doctor App | Doctor Web | Backend | Patient App |
|---|---|---|---|---|
| Vaccination History | `IMPLEMENTED` (`GET /doctors/pets/:petId/vaccinations`) | `IMPLEMENTED` (`GET /doctors/pets/:petId/vaccinations`) | `IMPLEMENTED` | `IMPLEMENTED` (`GET /pets/:id['vaccinations']`) |
| Vaccination Documents | `IMPLEMENTED` (`GET /doctors/pets/:petId/documents`, category `VACCINATION`) | `MISSING` (does not fetch/render uploaded documents) | `IMPLEMENTED` | `IMPLEMENTED` (`GET /records?recipientType=PET&petId=...`) |
| Structured Vaccination Records | `PARTIAL` (read-only) | `IMPLEMENTED` (read + write) | `IMPLEMENTED` (`PetVaccination` model) | `IMPLEMENTED` (read-only display) |
| Vaccine Administration | `MISSING` (no creation UI or `POST` method) | `IMPLEMENTED` (modal labeled `Administered`) | `PARTIAL` (no `doctorId` FK / provenance; accepts owner or vet) | `N/A` (read-only) |
| Vaccine Name and Date | `IMPLEMENTED` (display only) | `IMPLEMENTED` (`vaccineName`, `administeredDate`) | `IMPLEMENTED` (both required strings) | `IMPLEMENTED` (display) |
| Dose and Batch | `PARTIAL` (model/display supports `batchNumber`; **no `dose`**) | `PARTIAL` (`batchNumber` supported; **no `dose`**) | `PARTIAL` (`batchNumber` exists; **no `dose` column**) | `PARTIAL` (**no `dose` field**) |
| Next Due Date | `IMPLEMENTED` (display) | `IMPLEMENTED` (`dueDate`, optional) | `IMPLEMENTED` (`dueDate String?`) | `IMPLEMENTED` (`nextDueDate` display) |
| Appointment Linkage | `MISSING` | `MISSING` | `MISSING` (no `appointmentId` column) | `MISSING` |
| Clinical Encounter Linkage | `MISSING` | `MISSING` | `MISSING` (no `clinicalRecordId` column) | `MISSING` |
| Cross-Platform Synchronization | `PARTIAL` (reads vet-created records; cannot create) | `IMPLEMENTED` (writes to shared `pet_vaccinations`) | `IMPLEMENTED` (single PostgreSQL table) | `IMPLEMENTED` (pull-to-refresh required; no auto-poll) |

---

## 4. Existing Database Models (`backend/prisma/schema.prisma`)

1. **`Pet`** (`schema.prisma:3868-3894`): Central animal subject linked to `owner`, `vaccinations`, `clinicalRecords`, `appointments`, `medicalRecords`, `qrCodes`.
2. **`Appointment`** (`schema.prisma:2109-2144`): Has `petId String?`, `doctorProfileId String`, `patientProfileId String`, `recipientType String`, `status AppointmentStatus` (`SCHEDULED`, `CONFIRMED`, `IN_PROGRESS`, `COMPLETED`, `CANCELLED`, `RESCHEDULED`, `NO_SHOW`).
3. **`PetClinicalRecord`** (`schema.prisma:3925-3942`): `id`, `petId`, `doctorId`, `doctorName`, `diagnosis`, `treatmentPlan`, `notes`, `weightKg`, `temperatureC`, `createdAt`. **No `appointmentId`, no `updatedAt`, no unique constraint per appointment.**
4. **`PetVaccination`** (`schema.prisma:3907-3923`): `id`, `petId`, `vaccineName`, `administeredDate`, `dueDate?`, `batchNumber?`, `veterinarian?` (free-text string), `clinicName?`, `notes?`, `createdAt`. **No `doctorId` FK, no `dose`, no `appointmentId`, no `clinicalRecordId`, no `source`/`recordedByRole`, no `updatedAt`, no duplicate unique constraint.**
5. **`MedicalRecord` (`medical_records`)**: Separate storage for uploaded documents (including vaccination certificates classified as `VACCINATION` via `careid.ocr.v1` JSON in `clinical_notes`).

---

## 5. Existing Backend APIs

### Vaccination Endpoints
- **`POST /api/v1/doctors/pets/:petId/vaccinations`** (`doctor-pet.controller.ts:208-222`)
  - Roles: `DOCTOR`, `VETERINARIAN`, `DOCTOR_VET`, `ADMIN`, `SUPER_ADMIN`
  - Service: `PetService.addVaccination()` (`pet.service.ts:366-395`)
  - DTO: `AddPetVaccinationDto` (`pet.dto.ts:116-151`): `vaccineName` (required), `administeredDate` (required), `dueDate?`, `batchNumber?`, `veterinarian?`, `clinicName?`, `notes?`
  - Auth: Calls `verifyPetAccess(pet, userId, roles)`
  - Security/Data note: Trusts `dto.veterinarian` (falls back to raw `userId` UUID) instead of deriving `doctorId` + verified clinician name from authenticated doctor profile.
- **`GET /api/v1/doctors/pets/:petId/vaccinations`** (`doctor-pet.controller.ts:224-237`)
  - Roles: same as above; returns `PetVaccinationResponseDto[]`.
- **`POST /api/v1/pets/:id/vaccinations`** (`pet.controller.ts:139-152`) & **`GET /api/v1/pets/:id/vaccinations`** (`pet.controller.ts:154-166`)
  - Owner-facing endpoints writing/reading the **exact same `pet_vaccinations` table** with no provenance tag distinguishing self-reported vs. vet-administered vaccines.

### Appointment & Clinical Record Endpoints
- `GET /api/v1/doctors/pets/appointments` (`doctor-pet.controller.ts:85`) — authenticated vet's own exact-pet appointments.
- `POST /api/v1/doctors/pets/:petId/records` (`doctor-pet.controller.ts:135`) — creates standalone `PetClinicalRecord` (no `appointmentId`, `doctorId` derived from verified vet profile).
- `GET /api/v1/doctors/pets/:petId/documents` (`doctor-pet.controller.ts:151`) — streams uploaded documents (`CLINICAL_RECORD`, `MEDICAL_RECORD`, `VACCINATION`).
- **Blocked for `petId` appointments:** `POST /appointments/:id/start-visit` (`appointment.service.ts:2827`), `POST /appointments/:id/complete-consultation` (`appointment.service.ts:2794`), `PUT/PATCH /appointments/:id/status` for `IN_PROGRESS`/`COMPLETED` (`appointment.service.ts:1819-1821`).

---

## 6. Doctor App Findings (`D:\careid\CAREID_doctor_app`)

- **Vaccination reads**: `PetService.getPetVaccinations()` (`lib/data/services/careid_api_services.dart:1641`) → `GET /doctors/pets/:petId/vaccinations` (`lib/core/constants/api_constants.dart:253`). Displayed in `PetRecordsScreen` (`lib/features/medical_records/pet_records_screen.dart:207-235, 307-308, 353-382`) under **All Records** and **Vaccination** alongside uploaded `VACCINATION` certificates.
- **Vaccination writes**: **MISSING**. No `addPetVaccination` method in `PetService`, and no vaccination form/button in `PetRecordsScreen` or `_openAddEncounterSheet()` (`pet_records_screen.dart:1503-1675`).
- **Appointment consultation gaps**: `AppointmentsOverviewScreen` (`appointments_overview_screen.dart:121, 1428-1443`) bypasses `AppointmentDetailsScreen`, omits `appointmentId`, fetches only `limit: 50`, and has no Cancel / Start / Complete buttons.

---

## 7. Doctor Web Findings (`D:\careid\doctor_web`)

- **Vaccination reads + writes**: `VeterinaryPetPage.tsx` (`src/pages/pets/VeterinaryPetPage.tsx:93-99, 215-238, 666-681, 937-998`) calls `doctorPetService.addVaccination()` (`POST /doctors/pets/:petId/vaccinations`) and `getVaccinations()` (`GET /doctors/pets/:petId/vaccinations`). Fields: `vaccineName`, `administeredDate`, `dueDate`, `batchNumber`, `veterinarian`, `clinicName`, `notes`.
- **Missing on Doctor Web**: No `dose` field, no uploaded vaccination documents display (`GET /doctors/pets/:petId/documents` is not called), no `appointmentId`/`clinicalRecordId` linkage, no Start/Complete Consultation controls, and no sidebar link to `/veterinary/appointments`.

---

## 8. Patient App Findings (`D:\careid\CAREID_patient_app`)

In `PetProfilePage._buildVaccinationTab()` (`lib/features/pet/presentation/pages/pet_profile_page.dart:865-906`), the **Vaccination** tab explicitly separates two distinct data sources:
1. **`Vaccinations`** (`_vaccinations` from `GET /pets/:id['vaccinations']`) — displays **structured `PetVaccination` records**, including those created by a veterinarian via Doctor Web (vaccine name, administered date, next due date, status).
2. **`Vaccination Certificates`** (`_uploadedRecords` classified as `VACCINATION` from `GET /records?recipientType=PET&petId=...`) — displays **uploaded documents** (tappable → `PetDocumentDetailPage`).

No `COMPLETED` appointment gate exists; newly created vaccinations appear on pull-to-refresh or reopening the pet profile.

---

## 9. Confirmed Missing Components

### A. Appointment Lifecycle Gaps
- Nullable `appointmentId` FK + duplicate guard on `PetClinicalRecord`.
- Vet-specific Start Consultation (`SCHEDULED/CONFIRMED → IN_PROGRESS`) and Complete Consultation (`IN_PROGRESS → COMPLETED` requiring linked `PetClinicalRecord`) endpoints/branches without requiring QR scan.
- Appointment Details + `appointmentId` propagation + Start/Complete controls in both Doctor App and Doctor Web.

### B. Immunization Gaps
- **P0 Data integrity / provenance**: `PetVaccination` lacks `doctorId` FK and `source`/`recordedByRole` (owner-entered and vet-administered records share the same table and `veterinarian` accepts arbitrary client strings).
- **P1 Clinical parity**: Doctor App has **no** vaccination creation UI or `PetService.addPetVaccination()`. Doctor Web has **no** uploaded vaccination documents section.
- **P1 Schema completeness**: No `dose`, no `appointmentId`, no `clinicalRecordId`, no `updatedAt`, no edit endpoint, and no duplicate prevention.

---

## 10. Recommended Minimal Implementation Plan

1. **P0 — Security & Provenance (Backend):**
   - In `PetService.addVaccination()`, derive `veterinarian` display name server-side when called by a verified vet (never trust arbitrary `dto.veterinarian` or fall back to raw `userId`).
   - Add nullable columns via additive Prisma migration:
     - `PetClinicalRecord`: `appointmentId String?` (+ FK/index), `updatedAt`.
     - `PetVaccination`: `dose String?`, `doctorId String?`, `source String?` (e.g. `VET_ADMINISTERED` vs `OWNER_REPORTED`), `appointmentId String?`, `clinicalRecordId String?`, `updatedAt`.
   - Enforce duplicate-submission checks per `(petId, appointmentId)` (encounters) and `(petId, vaccineName, administeredDate, batchNumber)` (vaccinations).
2. **P1 — Veterinary Consultation Lifecycle (Backend + Clients):**
   - Add/extend vet consultation start & complete endpoints enforcing `doctorProfileId` ownership and exact `petId`, **without requiring QR verification**.
   - Keep human `start-visit`, `complete-consultation`, and QR verification untouched.
   - Update Doctor App and Doctor Web to pass `appointmentId` into pet chart/encounter forms and expose **Start Consultation** and **Complete Consultation**.
3. **P1 — Immunization Parity (Doctor App + Doctor Web):**
   - Add `PetService.addPetVaccination()` and `+ Vaccination` action/sheet in Doctor App `PetRecordsScreen` (optional during consultation — never mandatory for general consultations).
   - Add optional `dose`, `appointmentId`, and `clinicalRecordId` support to Doctor Web's vaccination modal, and display uploaded `VACCINATION` documents.
4. **P2 — Polish & Sync:**
   - Align `PetDocumentDetailPage._resolveCategory()` in Patient App with `PetProfilePage._classifyUploadedPetDoc()`.
   - Add sidebar link to `/veterinary/appointments` in `VeterinaryLayout.tsx` and fix `VeterinaryDashboardPage.tsx:407` mojibake (`Â·`).

---

## 11. Verification Evidence

- **Source-code verified:** All cited Prisma models, DTOs, controllers, services, Flutter screens/services, and React pages/services read directly from `D:\careid`.
- **Previously runtime-verified:** `GET /doctors/pets/appointments`, `POST /doctors/pets/:petId/records`, `GET /doctors/pets/:petId/documents` pass auth checks (`200` assigned vet, `403` human doctor & unassigned vet).
- **Not verified (write operations prohibited in read-only audit):** Creating a new `PetVaccination` record via API/UI, duplicate vaccination submission behavior, and appointment-linked encounter creation/completion (not yet implemented).

---

## 12. Final Answers

1. **Can veterinary doctors start consultations from scheduled appointments?** **No.** Blocked in backend (`appointment.service.ts:2827`) and missing in Doctor App and Doctor Web.
2. **Can veterinary doctors complete consultations?** **No.** Blocked in backend (`appointment.service.ts:2794, 1819-1821`) and missing in both clients.
3. **Are clinical encounters linked to appointments?** **No.** `PetClinicalRecord` has no `appointmentId` column and neither client sends one.
4. **Can veterinary doctors create structured vaccination records?** **Yes via Backend & Doctor Web (`POST /doctors/pets/:petId/vaccinations`). No via Doctor Flutter App** (read-only).
5. **Can vaccination records be created during consultation?** **No** — because active appointment consultations do not exist yet and `PetVaccination` has no `appointmentId` or `clinicalRecordId`.
6. **Can vaccination records be created outside appointments?** **Yes** — `POST /doctors/pets/:petId/vaccinations` (and owner `POST /pets/:id/vaccinations`) require only `petId`, `vaccineName`, and `administeredDate`.
7. **Does Doctor Web support the same immunization functionality as Doctor App?** **No — they are asymmetric.** Doctor Web supports creating + viewing structured vaccinations (no uploaded docs); Doctor App supports viewing structured vaccinations + uploaded docs (no creation).
8. **Does Patient App display doctor-created vaccination records?** **Yes** — under **Vaccination → Vaccinations** (from `GET /pets/:id['vaccinations']`), on pull-to-refresh or reopening the pet profile.
9. **Are vaccination documents separate from structured immunization records?** **Yes.** Structured records live in `pet_vaccinations` (`PetVaccination`); uploaded certificates live in `medical_records` (`MedicalRecord` with `careid.ocr.v1` JSON). Patient App shows them in two separate subsections.
10. **What exact changes are required to complete both workflows?** Additive schema fields (`appointmentId` on `PetClinicalRecord`; `dose`, `doctorId`, `source`, `appointmentId`, `clinicalRecordId` on `PetVaccination`), server-side vet provenance enforcement, vet consultation start/complete endpoints without QR requirement, appointment-linked encounter/vaccination UI in both doctor clients, and `+ Vaccination` in Doctor Flutter App.
