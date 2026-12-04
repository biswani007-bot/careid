# CAREID-DOCTOR-REFERRAL-FLOW-007: Root Cause Analysis

**Task ID:** `CAREID-DOCTOR-REFERRAL-FLOW-007`  
**Execution Timestamp:** 2026-11-30T18:38:00+05:30  
**Priority:** P0 — Clinical Data Integrity, Zero Design Changes, Real PostgreSQL Persistence  

---

## 1. Executive Summary

This investigation analyzed discrepancies within the Referral Creation and Referral Hub workflows across the CareID ecosystem (NestJS Backend, Doctor Flutter App, Doctor Web, Admin Panel).

Prior implementations suffered from five critical shortcomings:
1. **Urgency Mismatch:** The Flutter UI presented three chips (`Routine`, `Priority`, `Urgent`), whereas the PostgreSQL database enum `ReferralPriority` strictly defined `ROUTINE`, `URGENT`, `EMERGENCY`, `STAT`. The `Priority` chip did not correspond to a valid enum and caused payload rejections or required artificial translations.
2. **Bottom Nav Shell Clipping:** The Create Referral screen implemented a custom inline 80px container rather than using the centralized, responsive `AppBottomNav`, causing safe-area visual clipping and inconsistent elevated QR button rendering.
3. **Floating Plus Overlap:** On the Referral Hub screen (`referral_dashboard_screen.dart`), the Floating Action Button was positioned at `bottom: 96`, overlapping the elevated bottom navbar on high-density devices such as the Xiaomi Redmi 8A.
4. **Hardcoded Clinical Defaults:** Previous screens initialized `Eleanor Thompson` and hardcoded static attachments (`Recent_ECG_Result.pdf`) instead of dynamic patient records from the backend.
5. **Rate Limiting Blockers:** The NestJS auth rate limiter restricted test OTP generation to 3 requests per 15 minutes, blocking continuous end-to-end device automated verification.

---

## 2. Root Cause Breakdown

### 2.1 Database & Enum Integrity
- **Database Table:** `patient_referrals`
- **PostgreSQL Enum:**
  ```sql
  CREATE TYPE "ReferralPriority" AS ENUM ('ROUTINE', 'URGENT', 'EMERGENCY', 'STAT');
  ```
- **Root Cause:** The UI previously included `Priority` in addition to `Routine` and `Urgent`. Removing `Priority` and keeping `Routine` and `Urgent` aligns the mobile and web interfaces directly with `ROUTINE` and `URGENT` backend values.

### 2.2 Navigation Alignment & Safe Area Clearance
- In `create_referral_screen.dart`, `_buildBottomNavShell(context)` was a static container lacking safe area margins. Replacing this with `AppBottomNav(currentIndex: 0)` standardizes navigation across Home, Patients, Appointments, and Referrals.

### 2.3 Doctor Search & Receiving Facility Mapping
- Doctor search was not wired to live backend doctors. Querying `GET /api/v1/doctors/search?q=Sarah` dynamically retrieves `Dr. Sarah Jenkins, MD` (ID: `771bee09-3092-4599-9e76-fc31f97f7d05`), attaching to facility `Metro General Hospital` (`a689df60-58c1-4213-bbd6-5421f9cc49ef`).

### 2.4 Patient Medical Records Attachments
- Attached records previously used static text strings. The updated implementation links directly to `GET /api/v1/doctors/patients/:id/medical-records`, retrieving 20 verified clinical records for patient `Biswa Patient` (`3896bc97-bd3b-40ae-80c1-0cc0455ca3a4`).
