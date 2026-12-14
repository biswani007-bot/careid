# CareID — Veterinary Appointment → Consultation → Clinical Encounter → Visit Completion Audit

**Date:** 2026-12-14  
**Mode:** STRICT READ-ONLY AUDIT (no source code, schema, database, or APK modifications performed)  
**Scope:** `D:\careid\CAREID_doctor_app`, `D:\careid\doctor_web`, `D:\careid\backend`, `D:\careid\CAREID_patient_app`

---

## 1. Executive Summary

CareID has **working endpoints and screens for the two ends of the veterinary workflow**, but the **middle consultation lifecycle (`Start Consultation → Linked Clinical Encounter → Complete Consultation → COMPLETED`) is NOT implemented** in Backend, Doctor App, or Doctor Web:

- **Works today (source + runtime-verified earlier):**
  - Assigned veterinary appointment listing (`GET /api/v1/doctors/pets/appointments`) works in Doctor App, Doctor Web, and Backend.
  - Standalone pet clinical record creation (`POST /api/v1/doctors/pets/:petId/records`) works against `petId` + authenticated `doctorId` without requiring QR scanning.
  - Patient App reads saved `PetClinicalRecord` encounters immediately from `GET /api/v1/pets/:petId` under **Clinical Record** with no `COMPLETED` status gate (manual refresh required).
- **Blocked / Missing across all layers:**
  - `POST /api/v1/appointments/:id/start-visit` explicitly rejects pet appointments (`appointment.service.ts:2827`).
  - `POST /api/v1/appointments/:id/complete-consultation` explicitly rejects pet appointments (`appointment.service.ts:2794`).
  - `PUT/PATCH /api/v1/appointments/:id/status` explicitly rejects `IN_PROGRESS` and `COMPLETED` for pet appointments (`appointment.service.ts:1819-1821`).
  - `PetClinicalRecord` (`schema.prisma:3925-3942`) and `CreatePetClinicalRecordDto` (`pet.dto.ts:166-191`) have **no `appointmentId` column/FK**, no `updatedAt`, and no uniqueness guard against duplicate encounters for the same appointment.
  - Neither Doctor Flutter App nor Doctor Web passes `appointmentId` from Visits/Appointments into the pet chart or encounter form, and neither provides **Start Consultation** or **Complete Consultation** actions for veterinary visits.

**Standalone Pet QR scanning** remains completely separate and is **not required** for appointment-based access.

---

## 2. Feature Status Matrix

| Feature | Doctor App | Doctor Web | Backend | Overall Status |
|---|---|---|---|---|
| Appointment Listing | `PARTIAL` (`limit: 50`, no pagination loop) | `PARTIAL` (`page`/`limit=20`, no status/search filter) | `IMPLEMENTED` (`GET /doctors/pets/appointments`) | **PARTIAL** |
| Appointment Details | `MISSING` (`View Details` bypasses `AppointmentDetailsScreen` to `PetRecordsScreen`) | `MISSING` (links directly to `/veterinary/pets?petId=...`) | `IMPLEMENTED` (`GET /appointments/:id`) | **PARTIAL** |
| Start Consultation | `MISSING` (`_handleStartVisit()` throws for `pet != null`) | `MISSING` (no button or service call) | `BROKEN` (explicitly blocked at `appointment.service.ts:2827`) | **MISSING** |
| Pet Clinical History | `IMPLEMENTED` (`PetRecordsScreen` loads records, vaccinations, docs) | `IMPLEMENTED` (`VeterinaryPetPage` loads records, vaccinations, timeline) | `IMPLEMENTED` (`GET /doctors/pets/:petId/{records,vaccinations,timeline,documents}`) | **IMPLEMENTED** |
| Clinical Examination | `PARTIAL` (diagnosis, treatmentPlan, weightKg, temperatureC, notes) | `PARTIAL` (same 5 fields; no structured exam/vitals beyond weight & temp) | `PARTIAL` (`CreatePetClinicalRecordDto` supports those 5 fields only) | **PARTIAL** |
| Save Clinical Encounter | `IMPLEMENTED` (standalone via `+ Encounter` sheet) | `IMPLEMENTED` (standalone via encounter modal) | `IMPLEMENTED` (`POST /doctors/pets/:petId/records`) | **IMPLEMENTED** |
| Encounter-Appointment Link | `MISSING` (`appointmentId` not passed or accepted) | `MISSING` (`appointmentId` not read or sent) | `MISSING` (`PetClinicalRecord` has no `appointmentId` column) | **MISSING** |
| Complete Consultation | `MISSING` (no UI or `PetService` method) | `MISSING` (no UI or `doctorPetService` method) | `BROKEN` (blocked at `appointment.service.ts:2794` & `1819-1821`) | **MISSING** |
| Appointment `COMPLETED` | `PARTIAL` (UI tab exists, filtered by single date & first 50 items) | `PARTIAL` (raw status text; no Completed tab/filter) | `BLOCKED` (`PUT/PATCH /appointments/:id/status` rejects `COMPLETED` for pets) | **MISSING** |
| Patient App Synchronization | N/A | N/A | `IMPLEMENTED` (`GET /pets/:id` returns `clinicalRecords`) | **PARTIAL** *(no auto-refresh; encounters not tappable)* |

---

## 3. Existing Implementation

### A. Doctor Flutter App (`D:\careid\CAREID_doctor_app`)
- **Visits Screen**: `lib/features/appointments/appointments_overview_screen.dart`
  - Line `121`: Calls `PetService().getAssignedPetAppointments(limit: 50)` (`GET /doctors/pets/appointments`, `lib/core/constants/api_constants.dart:248`, `lib/data/services/careid_api_services.dart:1522-1554`).
  - Lines `122-186`: Maps `VeterinaryAppointmentItem` (`lib/data/models/api_models.dart:1154-1196`) into `_OverviewAppointmentItem` with `clinicalSubjectType: 'PET'`.
  - Lines `1428-1443`: `View Details` pushes `AppRoutes.petRecords` with `{'petId': item.rawAppointment.patient.id}` — omits `appointmentId` and skips `AppointmentDetailsScreen`.
  - Lines `1396-1403`: `Reschedule` pushes `AppRoutes.rescheduleAppointment` (uses generic `PUT /appointments/:id/reschedule` at `reschedule_appointment_screen.dart:91,179`). No Cancel button on vet cards.
  - Note: `NO_SHOW` is styled as cancelled (line `129`), but `isCancelledStatus()` (`lib/core/utils/appointment_metrics.dart:36-38`) only checks `'CANCELLED'`.
- **Appointment Details Screen**: `lib/features/appointments/appointment_details_screen.dart`
  - Supports `SELF` and `FAMILY_MEMBER` only (lines `153-176`, badge at `924`).
  - `_handleStartVisit()` (lines `335-400`) explicitly throws `StateError` when `appointment.pet != null` (line `350`).
  - `_documentConsultation()` (lines `1102-1134`) and `_completeDocumentedConsultation()` (lines `1136-1149`) are unreachable for `PET`.
- **Pet Clinical Encounter Creation**: `lib/features/medical_records/pet_records_screen.dart`
  - Lines `510-523`: `+ Encounter` button shown when `_isVetSession && _selectedPet != null`.
  - Lines `1503-1675`: `_openAddEncounterSheet()` captures `diagnosis` (required), `treatmentPlan`, `weightKg`, `temperatureC`, `notes`.
  - Calls `PetService().addPetClinicalRecord(...)` (`careid_api_services.dart:1587-1614`) → `POST /doctors/pets/:petId/records` (`api_constants.dart:252`). Does not accept or send `appointmentId`. `doctorId` is derived server-side.
- **Stale / Legacy Screens & Tests**:
  - `lib/features/veterinary/veterinary_home_screen.dart:386-398` still contains disabled `"Coming Soon"` tiles (unused by `AppBottomNav`).
  - `test/pet_records_test.dart` asserts obsolete `'Medical'`, `'Pets'`, `'Dental'` chips instead of `'All Records'`, `'Clinical Record'`, `'Medical Record'`, `'Vaccination'`.
  - No automated tests cover vet appointment consultation start/complete or encounter creation.

### B. Doctor Web (`D:\careid\doctor_web`)
- **Veterinary Appointments Page**: `src/pages/veterinary/VeterinaryAppointmentsPage.tsx` (lines `1-156`, route `/veterinary/appointments` in `src/routes/index.tsx:240-242`).
  - Calls `doctorPetService.getAssignedAppointments({ page })` (`limit=20`).
  - Actions: `Open animal chart` link (`/veterinary/pets?petId=...&tab=encounters`, **no `appointmentId`**), `Reschedule` (`PUT /api/v1/appointments/:id/reschedule`), `Cancel` (`PUT /api/v1/appointments/:id/cancel`).
  - Missing: sidebar nav link to `/veterinary/appointments` in `VeterinaryLayout.tsx`, search/date/status filters, Start Consultation, Complete Consultation, No-Show.
  - Minor UI bug: `VeterinaryDashboardPage.tsx:407` contains mojibake (`Â·`).
- **Health Vault Chart**: `src/pages/pets/VeterinaryPetPage.tsx` (lines `1-1041`, route `/veterinary/pets`).
  - Reads `petId`, `search`, and `tab` (`vaccinations` or default `encounters`); links using `?tab=vault` silently fall back to `encounters`.
  - **Does NOT read or use `appointmentId`**.
  - Encounter modal submits `{ diagnosis, treatmentPlan, notes, weightKg, temperatureC }` to `POST /api/v1/doctors/pets/:petId/records` (`doctorPetService.ts:171-183`), protected against double-submit via `encounterPending.current`.
- **Tests**: `package.json` runners (`tests/e2e/runner.ts`, `tests/e2e/consultations/runner.ts`) cover OCR and human Treatment Offer workflows only; no veterinary workflow suites are registered.

### C. Backend (`D:\careid\backend`)
- **Prisma Models (`prisma/schema.prisma`)**:
  - `Appointment` (lines `2109-2144`): Has `petId String?`, `doctorProfileId String`, `patientProfileId String`, `recipientType String` (`@default("SELF")`), `status AppointmentStatus` (`SCHEDULED`, `CONFIRMED`, `IN_PROGRESS`, `COMPLETED`, `CANCELLED`, `RESCHEDULED`, `NO_SHOW`).
  - `Pet` (lines `3868-3894`): Relations to `owner`, `vaccinations`, `clinicalRecords`, `appointments`, `medicalRecords`, `qrCodes`.
  - `PetClinicalRecord` (lines `3925-3942`): Has `id`, `petId`, `doctorId`, `doctorName`, `diagnosis`, `treatmentPlan`, `notes`, `weightKg`, `temperatureC`, `createdAt`. **Missing `appointmentId` FK, `updatedAt`, and unique constraint per appointment.**
  - `PetVaccination` (lines `3907-3923`): `petId`-scoped only; no `appointmentId`.
- **Veterinary Endpoints (`src/modules/pet/presentation/controllers/doctor-pet.controller.ts`)**:
  - `GET /doctors/pets` & `/doctors/pets/directory` (line `44`)
  - `GET /doctors/patients/:patientProfileId/pets` (line `70`)
  - `GET /doctors/pets/appointments` (line `85`) — authenticated vet's own exact-pet appointments
  - `GET /doctors/pets/owners` (line `95`)
  - `GET /doctors/pets/:petId` (line `105`)
  - `GET /doctors/pets/:petId/timeline` (line `120`)
  - `POST /doctors/pets/:petId/records` (line `135`) — `CreatePetClinicalRecordDto` (`diagnosis`, `treatmentPlan?`, `notes?`, `weightKg?`, `temperatureC?`)
  - `GET /doctors/pets/:petId/documents` (line `151`) + attachment streaming (line `167`)
  - `GET /doctors/pets/:petId/records` (line `193`)
  - `POST /doctors/pets/:petId/vaccinations` (line `208`) & `GET` (line `224`)
- **Appointment Lifecycle Endpoints (`src/modules/appointment/presentation/controllers/appointment.controller.ts`)**:
  - `GET /appointments/:id` (line `117`)
  - `PUT/PATCH /appointments/:id/reschedule` (lines `127, 141`)
  - `PUT/PATCH /appointments/:id/cancel` (lines `153, 167`)
  - `PUT/PATCH /appointments/:id/status` (lines `179-180`) — **blocks `IN_PROGRESS` & `COMPLETED` when `appt.petId` is set** (`appointment.service.ts:1819-1821`).
  - `POST /appointments/:id/complete-consultation` (line `357`) — `@Roles('DOCTOR')` only; **blocks `appointment.petId`** (`appointment.service.ts:2794`).
  - `POST /appointments/:id/start-visit` (line `364`) — **blocks `appointment.petId`** (`appointment.service.ts:2827`).

### D. Patient App Synchronization (`D:\careid\CAREID_patient_app`)
- `PetService.getPetById(petId)` (`lib/features/pet/data/pet_service.dart:37-61`) → `GET /pets/:petId` returns embedded `clinicalRecords` and `vaccinations`.
- `PetProfilePage` (`lib/features/pet/presentation/pages/pet_profile_page.dart`):
  - **Clinical Record** tab (lines `781-829`) renders `Clinical Encounters` (`_clinicalRecords`), `Uploaded Clinical Records` (`_uploadedRecords` classified as `CLINICAL_RECORD`), and `Veterinary Appointments` (`_appointments` from `GET /appointments?petId=...`).
  - **No `COMPLETED` gate** exists in Flutter: saved encounters appear immediately upon pull-to-refresh or reopening the profile (no automatic polling / sync listener).
  - **Medical Record** tab shows only uploaded documents classified as `MEDICAL_RECORD`.
  - **Vaccination** tab shows `Vaccinations` and `Vaccination Certificates`.
  - **Limitation**: Encounter cards (`_buildEncounterCard`, lines `1172-1262`) are read-only and non-tappable. `PetDocumentDetailPage` (`pet_document_detail_page.dart`) supports uploaded `MedicalRecord` documents only — not `PetClinicalRecord` encounters.
  - **Category inconsistency**: `PetDocumentDetailPage._resolveCategory()` (lines `135-163`) skips `petCategory`/`recordCategory` and checks OCR `documentType`/`title` substrings before honoring explicit `MEDICAL_RECORD`, so its badge can disagree with the tab in `PetProfilePage`.

---

## 4. Missing Workflow Components (Required for End-to-End Flow)

To enable:
```text
Appointment (SCHEDULED) → Start Consultation (IN_PROGRESS) → Linked Clinical Encounter → Complete Consultation (COMPLETED) → Visit History & Patient Sync
```

1. **Database / Prisma (`schema.prisma` + additive migration):**
   - Add nullable `appointmentId String? @map("appointment_id")` (+ optional FK to `appointments.id` and index/unique guard for active/completed consultation linkage) to `PetClinicalRecord`.
   - Optionally add `updatedAt DateTime @updatedAt @map("updated_at")` if encounters can be edited during an `IN_PROGRESS` consultation.
2. **Backend (`backend`):**
   - Veterinary-specific consultation start endpoint (or pet-aware branch) allowing the assigned verified veterinarian to move `SCHEDULED/CONFIRMED → IN_PROGRESS` without QR scanning, checking `doctorProfileId` ownership and exact `petId`.
   - Accept optional `appointmentId` in `CreatePetClinicalRecordDto` / `POST /doctors/pets/:petId/records`, validate `appointment.petId === petId` and `appointment.doctorProfileId === verifiedDoctor.id`, and enforce idempotency / duplicate protection per appointment.
   - Veterinary-specific consultation completion endpoint (or pet-aware branch) requiring at least one linked `PetClinicalRecord` for that `appointmentId` and transitioning `IN_PROGRESS → COMPLETED` atomically with audit logging.
   - Keep human `start-visit`, `complete-consultation`, and QR verification untouched.
3. **Doctor Flutter App (`CAREID_doctor_app`):**
   - Add **Appointment Details** support for `PET` appointments (or pass `appointmentId` into `PetRecordsScreen` + dedicated consultation banner/header).
   - Add **Start Consultation** action on scheduled vet appointments (without requiring QR scan).
   - Wire `+ Encounter` to send `appointmentId` when launched from an appointment.
   - Add **Complete Consultation** action that transitions the appointment to `COMPLETED` once the encounter is saved.
   - Paginate `getAssignedPetAppointments` beyond `limit: 50`, add Cancel button on vet cards, and align `NO_SHOW` badge/tab counting.
4. **Doctor Web (`doctor_web`):**
   - Add sidebar link to `/veterinary/appointments` and add search/status tabs (`Upcoming`, `Completed`, `Cancelled`).
   - Pass `appointmentId` in `/veterinary/pets?petId=...&appointmentId=...&tab=encounters`.
   - Add **Start Consultation** and **Complete Consultation** controls wired to the new/extended backend endpoints.
   - Display `appointmentId` / visit status on linked encounters and completed history.
   - Fix `?tab=vault` fallback and `VeterinaryDashboardPage.tsx:407` mojibake (`Â·`).
5. **Patient App (`CAREID_patient_app`):**
   - Align `PetDocumentDetailPage._resolveCategory()` with `PetProfilePage._classifyUploadedPetDoc()` so explicit `petCategory`/`recordCategory` always matches.
   - Optionally add an encounter detail view or auto-refresh listener (`AppDataSyncManager`) when returning to a pet profile.

---

## 5. Doctor App vs Doctor Web Differences

| Area | Doctor Flutter App | Doctor Web |
|---|---|---|
| Appointments pagination | Single fetch `limit: 50` (no pagination) | Paginated `limit: 20` (Prev/Next) |
| Status tabs / filters | `Upcoming` / `Completed` / `Cancelled` (date-scoped) | None (flat list across dates) |
| Cancel appointment | Not exposed on vet card | Exposed (`PUT /appointments/:id/cancel`) |
| Reschedule appointment | Uses `RescheduleAppointmentScreen` | Inline modal (`PUT /appointments/:id/reschedule`) |
| View/Open chart | `View Details` → `PetRecordsScreen` (`petId` only) | `Open animal chart` → `/veterinary/pets?petId=...` (`petId` only) |
| Sidebar discoverability | Bottom nav `Visits` tab | No sidebar link (reachable via Dashboard only) |
| Encounter fields | `diagnosis`, `treatmentPlan`, `weightKg`, `temperatureC`, `notes` | Identical 5 fields |
| Appointment linkage | None | None |
| Start / Complete Visit | None | None |
| Document viewer | `PetDocumentDetailScreen` (streaming attachment) | Timeline & encounter list |

---

## 6. Verification Evidence vs. Unverified Runtime Items

- **Source-code verified:** All file paths, line numbers, Prisma models, DTO fields, controller routes, guards, UI controls, and missing links above were read directly from `D:\careid`.
- **Previously runtime-verified (this session):**
  - `GET /api/v1/doctors/pets/appointments?page=1&limit=50` returns HTTP `200` with 4 appointments for verified vet `Dr. Biswann Prhan` and HTTP `403` for human doctor `+16505550003`.
  - `POST /api/v1/doctors/pets/:petId/records` and `GET /api/v1/doctors/pets/:petId/documents` pass authorization checks (`200` assigned vet, `403` human doctor & unassigned vet).
- **Not executed (write operations disallowed in read-only audit):**
  - Runtime test of creating a new `PetClinicalRecord` linked to an appointment (schema/DTO do not support `appointmentId` yet).
  - Runtime test of `POST /appointments/:id/start-visit` or `complete-consultation` on a `petId` appointment (verified via source guard that both throw `BadRequestException`).
