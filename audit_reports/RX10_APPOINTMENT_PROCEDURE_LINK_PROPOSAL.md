# RX-10 Safe Preparation: `AppointmentProcedureLink` Design Proposal

**Scope**: Read-only design analysis of `D:\careid\backend\prisma\schema.prisma` and `D:\careid\backend\src\modules\appointment\application\use-cases\appointment.service.ts`. No schema, migration, or production files were modified.

---

## 1. Can Appointment Creation Safely Populate `AppointmentProcedureLink`?

**Not yet as-is; it requires explicit procedure selection and transactional creation.**

Currently, `AppointmentService.bookAppointment` (`appointment.service.ts:440–910`) accepts `dto.treatmentOfferId` (optional), calls `this.clearanceService.validateOfferReadinessForBooking(dto.treatmentOfferId)` (`lines 621–623`), and appends `[Treatment Offer: ${dto.treatmentOfferId}]` to `appointment.notes` (`lines 859–864`).

`AppointmentProcedureLink` (`schema.prisma:4204–4229`) requires:
- `appointmentId`
- `treatmentOfferId`
- `treatmentOfferProcedureId` (non-nullable FK to `TreatmentOfferProcedure`)
- `treatmentOfferVersion` (non-nullable `Int`)
- `patientProfileId`
- `familyMemberId` (nullable)
- `linkedByUserId`

Because `bookAppointment` only receives `treatmentOfferId` (not `treatmentOfferProcedureId` or an array of selected procedure IDs), and a `TreatmentOffer` can have multiple `TreatmentOfferProcedure` rows (`schema.prisma:3426, 3444–3465`), appointment creation **cannot** safely guess or infer which procedure(s) to link. To populate `AppointmentProcedureLink` safely at booking time:
1. The booking DTO must accept explicit `treatmentOfferProcedureId` (or `treatmentOfferProcedureIds[]`) alongside `treatmentOfferId`.
2. Creation of `Appointment` and `AppointmentProcedureLink` must occur inside the same database transaction so an appointment is never left without its intended link (or vice versa).
3. `AppointmentProcedureLink` is explicitly documented as immutable (`schema.prisma:4202–4203`); legacy appointments with only note text must not be backfilled by parsing `notes`.

---

## 2. Existing Foreign Keys and Uniqueness Constraints

In `AppointmentProcedureLink` (`schema.prisma:4204–4229`):
- **Foreign Keys** (all `onDelete: Restrict, onUpdate: Restrict`):
  - `appointmentId` → `Appointment.id`
  - `treatmentOfferId` → `TreatmentOffer.id`
  - `treatmentOfferProcedureId` → `TreatmentOfferProcedure.id`
  - `patientProfileId` → `PatientProfile.id`
  - `familyMemberId` (nullable) → `FamilyMember.id`
  - `linkedByUserId` → `User.id`
- **Uniqueness Constraint**:
  - `@@unique([appointmentId, treatmentOfferProcedureId, treatmentOfferVersion], map: "rx10_appointment_procedure_version_key")`
- **Indexes**:
  - `[treatmentOfferId, treatmentOfferVersion]` (`rx10_link_offer_version_idx`)
  - `[treatmentOfferProcedureId]` (`rx10_link_procedure_idx`)
  - `[patientProfileId, familyMemberId]` (`rx10_link_subject_idx`)
  - `[familyMemberId]` (`rx10_link_family_idx`)

**Implication**: One appointment can link multiple distinct `TreatmentOfferProcedure` rows (or versions), but cannot link the same `(appointmentId, treatmentOfferProcedureId, treatmentOfferVersion)` tuple twice. `Restrict` referential actions prevent accidental cascading deletion of linked offers, procedures, appointments, or subjects.

---

## 3. `SELF` vs `FAMILY_MEMBER` Linkage

- In `Appointment` (`schema.prisma:2119–2120`), `recipientType` defaults to `"SELF"` and `familyMemberId` is nullable.
- In `bookAppointment` (`appointment.service.ts:453–458`):
  - `recipientType === 'SELF'` forbids `familyMemberId`.
  - `recipientType === 'FAMILY_MEMBER'` requires `familyMemberId`, and verifies the `FamilyMember` belongs to `resolvedPatientProfileId` and is not `ARCHIVED` (`lines 471–485, 497–511`).
- In `AppointmentProcedureLink` (`schema.prisma:4210–4211`):
  - For `SELF`: `patientProfileId = resolvedPatientProfileId`, `familyMemberId = null`.
  - For `FAMILY_MEMBER`: `patientProfileId = resolvedPatientProfileId`, `familyMemberId = dto.familyMemberId`.
- **Subject Consistency Requirement**: `TreatmentOffer` also carries `patientProfileId` and `familyMemberId` (`schema.prisma:3397–3398`). The linkage logic must enforce that `(patientProfileId, familyMemberId)` on the `AppointmentProcedureLink` matches both the `Appointment` and the `TreatmentOffer` (i.e., `offer.patientProfileId === resolvedPatientProfileId` and `(offer.familyMemberId ?? null) === (dto.familyMemberId ?? null)`).

---

## 4. Treatment-Offer Ownership & Integrity Validation

Before creating `AppointmentProcedureLink`, `bookAppointment` (or a dedicated linker service) must validate:
1. **Offer existence & status**: `TreatmentOffer` exists and is in a bookable status (e.g., accepted/approved per `TreatmentOfferStatus`, not `DRAFT`, `CANCELLED`, or expired `validUntil`).
2. **Subject ownership**: `offer.patientProfileId === resolvedPatientProfileId` and `(offer.familyMemberId ?? null) === (dto.familyMemberId ?? null)`.
3. **Provider / facility alignment**: `offer.doctorProfileId === dto.doctorProfileId` (and `offer.facilityId === resolvedFacilityId` if applicable).
4. **Procedure membership**: Each `treatmentOfferProcedureId` belongs to `dto.treatmentOfferId` (`procedure.treatmentOfferId === offer.id`).
5. **Version pinning**: `treatmentOfferVersion` on `AppointmentProcedureLink` must be populated from `offer.version` (`schema.prisma:3417`) at link creation time.

---

## 5. Can Existing Clearance Records Reference `AppointmentProcedureLink`?

**No.**
- `TreatmentOfferClearanceRecord` (`schema.prisma:4145–4173`) is keyed 1:1 to `TreatmentOffer` via `treatmentOfferId String @unique`, and `ClearanceDecisionItem` (`schema.prisma:4175–4200`) belongs to `TreatmentOfferClearanceRecord` via `clearanceRecordId`.
- Neither `TreatmentOfferClearanceRecord` nor `ClearanceDecisionItem` has an `appointmentProcedureLinkId` or `appointmentId` foreign key.
- `ClearanceRequirement` (`schema.prisma:4068–4098`) and `ClearancePolicy` (`schema.prisma:4100–4125`) are policy/template definitions and do not reference `AppointmentProcedureLink`.
- Clearance records are offer-level readiness gates evaluated before/at booking (`validateOfferReadinessForBooking(dto.treatmentOfferId)`), whereas `AppointmentProcedureLink` is an appointment-level execution binding.

---

## 6. Independent Procedural Consent Evidence Requirements

- `SecurityConsentRecord` (`schema.prisma:2999–3022`) is a general patient-level consent record (`patientId`, `consentType`, `status`, `authorizedDoctorId`, `authorizedFacilityId`, `accessScope`) with no foreign key to `TreatmentOffer`, `TreatmentOfferProcedure`, or `AppointmentProcedureLink`. It is **not** procedure-specific consent evidence.
- `ProceduralConsentEvidence` (`schema.prisma:4246–4260+`) is explicitly designed for independent, versioned procedural consent:
  - It pins `treatmentOfferId`, `treatmentOfferProcedureId`, `treatmentOfferVersion`, `patientProfileId`, `familyMemberId`, `consentScope`, `documentVersionId`, `documentSha256`, and `signerUserId` **even before booking**.
  - `appointmentProcedureLinkId` is optional (`String?`), and when present, constrains the consent to one exact `AppointmentProcedureLink`.
- Therefore, `AppointmentProcedureLink` creation does **not** replace `ProceduralConsentEvidence`, nor should `SecurityConsentRecord` be overloaded as procedural consent.

---

## 7. Are Additional Schema Fields Genuinely Necessary?

**No.** All required fields, foreign keys, uniqueness constraints, and indexes for safe `AppointmentProcedureLink` population already exist in `schema.prisma:4204–4229`:
- `appointmentId`, `treatmentOfferId`, `treatmentOfferProcedureId`, `treatmentOfferVersion`
- `patientProfileId`, `familyMemberId`
- `linkedByUserId`, `linkedAt`
- `@@unique([appointmentId, treatmentOfferProcedureId, treatmentOfferVersion])`

No schema or migration changes are needed for RX-10 appointment-procedure linkage. The remaining work is purely application-layer: extending the booking DTO to accept explicit `treatmentOfferProcedureId`(s), validating offer/procedure/subject/provider ownership, and creating `AppointmentProcedureLink` rows transactionally during `bookAppointment`.
