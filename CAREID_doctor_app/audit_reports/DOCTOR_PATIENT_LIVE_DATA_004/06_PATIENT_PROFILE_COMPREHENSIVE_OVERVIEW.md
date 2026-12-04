# 06 — PATIENT PROFILE COMPREHENSIVE CLINICAL OVERVIEW

**TASK ID:** CAREID-DOCTOR-PATIENT-LIVE-DATA-004  
**DATE:** 2026-11-30  
**TARGET SCREEN:** `PatientProfileScreen` (`lib/features/patients/patient_profile_screen.dart`)

---

## 1. Mapped Clinical Record Categories

1. **Overview Tab:**
   - **Patient Header:** Full name, age, gender, blood group, stable CareID.
   - **Clinical Alerts:** Live allergies (`Penicillin`, `Peanuts`) dynamically chips-mapped.
   - **Other Relevant Info:** Real height (`180 cm`), real weight (`78.5 kg`), blood group pill (`Recorded`).
   - **Latest Vitals Bento Grid:** `122/78 mmHg`, `68 bpm`, `97.9°F`, `98% SpO2`.
   - **Current Medications:** Real prescriptions with `VIEW ALL` link.
   - **Insurance:** `Aetna Health Network`, `Policy: #AET-VERIFY-001`, active badge.
   - **Care Team & Contacts:** Authenticated doctor name and real emergency contact (`Jane Doe`).
2. **Records Tab:** Routes to `MedicalRecordsTimelineScreen` with `patient` argument preserved.
3. **Labs Tab:** Routes to `UploadCenterScreen` with `patient` argument preserved.
4. **Prescriptions Tab:** Routes to `PrescriptionHistoryScreen` with `patient` argument preserved.
5. **Timeline Tab:** Routes to `MedicalRecordsTimelineScreen` with `patient` argument preserved.
