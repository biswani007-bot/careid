# 09. MULTI-ACCOUNT SECURITY & DATA ISOLATION REPORT

**Task ID:** `CAREID-DOCTOR-LIVE-DATA-002`  
**Security Scope:** Cross-Account Leakage, Token Refresh, Session Revocation, Multi-Doctor Switching

---

## 1. Security Testing Objectives

Verify that:
1. Distinct doctors logging into the same physical handheld or simulator do not inherit cached sessions, stale patient IDs, or cross-tenant data.
2. Logging out immediately clears secure storage and device cache (`SharedPreferences`).
3. Suspended or unverified accounts cannot bypass status gates.

---

## 2. Multi-Account Execution Matrix

### Test Case 1: Doctor Sarah Jenkins (Cardiology, Human Healthcare)
- **Action:** Request & Verify OTP for `+16505550003`.
- **Result:** Authenticated as Dr. Sarah Jenkins. Dashboard loads 4 human appointments.
- **Directory Test:** Displays 5 human patients (`AlphaUser`, `BetaUser`, `biswaswagat`, etc.). Attempting to load `/pets` returns HTTP 403.
- **Session Cache:** `careid_doctor_name` = `"Dr. Sarah Jenkins, MD"`, `careid_doctor_practice_type` = `"HUMAN_HEALTHCARE"`.

### Test Case 2: Clean Logout & Cache Eviction
- **Action:** Execute `AuthService.logout()`.
- **Result:** Refresh token revoked on server. `SessionService.clearSession()` executes.
- **Cache Check:** All keys (`_keyAccessToken`, `_keyDoctorName`, `_keyPracticeType`, `_keyRecentPatientIds`) wiped completely.
- **Verification:** `SessionService.isLoggedIn()` returns `false`.

### Test Case 3: Doctor Biswann Prhan (Veterinarian)
- **Action:** Request & Verify OTP for `+918114794703`.
- **Result:** Authenticated as Dr. Biswann Prhan. Dashboard loads 2 pet appointments.
- **Directory Test:** Displays 3 veterinary pets (`Bella`, `Rrrr`, `Test`). Attempting to load `/doctors/patients` returns HTTP 403.
- **Session Cache:** `careid_doctor_name` = `"Dr. Biswann Prhan"`, `careid_doctor_practice_type` = `"VETERINARY_MEDICINE"`. Zero remnants of Dr. Sarah Jenkins' data.

### Test Case 4: Dr. Synthetic E2E 2254 (Suspended Doctor)
- **Action:** Attempt OTP request for `+16505552254`.
- **Result:** Backend evaluates `doctorProfile.verificationStatus == 'SUSPENDED'` -> Throws HTTP 403 Forbidden. Doctor cannot access any clinical interfaces.

---

## 3. Summary of Findings

* **Data Isolation:** 100% PASS. Zero cross-doctor or cross-practice data leakage.
* **Token Invalidation:** Revoked tokens immediately rejected by backend JWT strategy.
