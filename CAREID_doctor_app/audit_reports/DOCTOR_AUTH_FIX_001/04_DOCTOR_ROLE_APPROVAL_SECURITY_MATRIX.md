# CAREID DOCTOR ROLE & APPROVAL SECURITY MATRIX
**Task ID:** `CAREID-DOCTOR-AUTH-001`
**Document:** `04_DOCTOR_ROLE_APPROVAL_SECURITY_MATRIX.md`
**Timestamp:** `2026-11-30T06:59:30+05:30`

---

## 1. Security Access Control Matrix

The table below governs access to the CareID Doctor application features based on Doctor Approval Status and Role:

| Account State | Role | Verification Status | OTP Request | OTP Verify | Clinical Dashboard | Patient Records | Write Rx / Notes | Navigation Destination |
|---|---|---|---|---|---|---|---|---|
| **Active Approved Doctor** | `DOCTOR` | `VERIFIED` | Allowed (200) | Allowed (200) | **Granted** | **Granted** | **Granted** | `AppRoutes.dashboard` |
| **Active Approved Vet** | `VETERINARIAN` | `VERIFIED` | Allowed (200) | Allowed (200) | **Granted** | **Granted** | **Granted** | `AppRoutes.dashboard` |
| **Pending Doctor** | `DOCTOR` | `PENDING` | Allowed (200) | Allowed (200) | **Blocked** | **Blocked** | **Blocked** | `DoctorAuthErrorScreen` |
| **Suspended Doctor** | `DOCTOR` | `SUSPENDED` | Blocked (401) | N/A | **Blocked** | **Blocked** | **Blocked** | Login Screen Error |
| **Rejected Doctor** | `DOCTOR` | `REJECTED` | Blocked (401) | N/A | **Blocked** | **Blocked** | **Blocked** | Login Screen Error |
| **Patient Only** | `PATIENT` | N/A | Blocked (403) | N/A | **Blocked** | **Blocked** | **Blocked** | "Account does not have active doctor profile" |
| **Unregistered Phone** | None | N/A | Blocked (401) | N/A | **Blocked** | **Blocked** | **Blocked** | "Account is inactive or blocked" |

---

## 2. Multi-Role Account Handling

1. **Role Coexistence:** A user account may possess both `PATIENT` and `DOCTOR` roles in `user_roles`.
2. **Explicit Role Gating:** When initiating OTP from the Doctor App, the request explicitly passes `"role": "DOCTOR"`.
3. **Backend Validation:** The backend inspects `user_roles` specifically for `DOCTOR` or `VETERINARIAN`. Having a `PATIENT` role does not grant doctor app access, nor does possessing a doctor profile compromise patient data isolation.
4. **Session Sanitization:** Calling `logout()` in `SessionService` purges both access and refresh tokens, user identity metadata, cached doctor profile attributes, and biometric keys from device secure storage.
