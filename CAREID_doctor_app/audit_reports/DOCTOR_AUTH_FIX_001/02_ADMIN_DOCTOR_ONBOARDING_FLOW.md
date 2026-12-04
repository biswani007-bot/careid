# CAREID ADMIN DOCTOR ONBOARDING & VERIFICATION LIFECYCLE
**Task ID:** `CAREID-DOCTOR-AUTH-001`
**Document:** `02_ADMIN_DOCTOR_ONBOARDING_FLOW.md`
**Timestamp:** `2026-11-30T06:58:30+05:30`

---

## 1. End-to-End Doctor Lifecycle Architecture

The CareID identity ecosystem operates an integrated physician registry connecting Admin Web, Backend API, PostgreSQL, and Doctor Flutter Mobile App:

```
[ Hospital Administrator (Admin Web) ]
                  │
                  ▼
         POST /api/v1/admin/doctors
  (Creates User + DoctorProfile + Role)
                  │
                  ▼
      [ PostgreSQL Master Database ]
   users (phone, status='ACTIVE')
   doctor_profiles (verification_status='PENDING' -> 'VERIFIED')
   user_roles (roleId -> DOCTOR / VETERINARIAN)
                  │
                  ▼
       [ Doctor Flutter Mobile App ]
 1. Enter Registered Phone (+16505550003 / +918114794703)
 2. POST /api/v1/auth/otp/request (Validates DOCTOR role & active status)
 3. POST /api/v1/auth/otp/verify (Validates challenge & code '123456')
 4. Backend returns JWT + DoctorProfile entity
 5. App verifies verification_status == 'VERIFIED'
                  │
       ┌──────────┴──────────┐
       ▼                     ▼
[ If PENDING ]         [ If VERIFIED ]
DoctorAuthErrorScreen   AppRoutes.dashboard
(Access blocked with    (Loads live profile, queue,
 admin notice)           & appointments via GET /doctors/me)
```

---

## 2. Onboarding Steps in Admin Web (`Admin_web`)

1. **Administrator Navigation:** Administrator logs into Admin Web (`http://localhost:5173`) and navigates to **User Management** -> **Doctors Directory** -> **Add New Doctor**.
2. **Doctor Registration Data:**
   * Full Name (e.g. `Dr. Sarah Jenkins, MD` or `Dr. Biswann Prhan`)
   * Mobile Phone (E.164 formatted: `+16505550003`, `+918114794703`)
   * Email Address
   * Primary Specialization (`Cardiology`, `Veterinary Medicine`, `Pediatrics`, etc.)
   * Medical License Number (`LIC-MD-2026-9081`)
   * Facility / Hospital Affiliation (`City General Hospital`, `St. Jude Hospital`)
   * Care Domain (`HUMAN_HEALTHCARE` or `VETERINARY_MEDICINE`)
3. **Identity Creation:** The backend creates an `ACTIVE` record in `users`, associates the `DOCTOR` role in `user_roles`, and generates a `doctor_profiles` record with initial status `PENDING`.
4. **Credential Verification & Approval:** Administrator reviews verified state medical board credentials, checks medical registration, and clicks **Approve Doctor**. This sets `verification_status = 'VERIFIED'` in PostgreSQL.
5. **Doctor Mobile Activation:** The doctor opens the CareID Doctor App, enters their registered mobile number, verifies with OTP, and gains immediate authorized clinical access.
