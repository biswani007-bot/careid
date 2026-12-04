# 03 — TODAY'S PATIENTS & APPOINTMENT NAVIGATION AUDIT

**TASK ID:** CAREID-DOCTOR-PATIENT-LIVE-DATA-004  
**DATE:** 2026-11-30  
**ENDPOINT AUDITED:** `GET /api/v1/appointments`

---

## 1. Dashboard Flow Binding

- **Card Action:** Tapping the `TODAY'S PATIENTS` numeric metric card (node 10:1146) on the Doctor Dashboard routes directly to `AppRoutes.appointmentsOverview`.
- **Live Counter:** Loaded dynamically via `AppointmentService().getAppointments()` matching `appointmentDate == today` or active status.
- **Appointment Data Structure:**
  - `appointmentNumber`: `APT-20261127-35CDD5`
  - `patientProfileId`: `3896bc97-bd3b-40ae-80c1-0cc0455ca3a4`
  - `patient`: `Biswa Patient` (`PT-CAREID-2026-0004`)
  - `facility`: `Metro General Hospital`
  - `status`: `SCHEDULED`
- **Result:** Tapping any appointment item passes the full live `patient` model directly to `AppRoutes.patientSummary`, ensuring the patient ID is preserved.
