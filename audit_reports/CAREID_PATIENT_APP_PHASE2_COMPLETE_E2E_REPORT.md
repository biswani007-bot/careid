# CareID Patient App — Phase 2 Testing Report

**Date:** 2026-12-15  
**Device:** Physical Android `0025565BN000479` (`A001T`, `1080x2392`, density 420 / override 375)  
**Package:** `com.example.care_id_doctor_app` (`versionName=1.0.0`, `versionCode=1`)  
**Backend:** Local Docker integration API (`http://127.0.0.1:3001/api/v1` via `adb reverse tcp:3001 tcp:3001`, HTTP `200 OK`)  
**Test Account:** Existing logged-in synthetic patient `testing` (`PT-1797256129611`)  
**Evidence Folder:** `D:\careid\audit_reports\patient_app_phase2_evidence`  
**Mode:** TESTING-ONLY (koi source code edit, bug fix, DB reset, ya production change nahi; koi real emergency call, notification, ya real booking nahi)

---

## 1. Overall Result

Phase 2 mein humne Phase 1 ke baad bache hue important screens aur real interactive flows ko physical Android par manually test kiya. **Core app stability achhi hai** (cold restart ke baad session persist raha, Camera launch hua, booking calendar live backend slots dikhata hai, QR Access History & Share modal chal rahe hain, SOS missing primary contact ko safely block karta hai).

Lekin Phase 2 mein **aur bade fake/hardcoded clinical data bugs aur navigation bugs** saamne aaye hain — khaaskar **`Doctor Profile` screen par** (Oncology doctor par fake `Mount Sinai Hospital • Heart Center`, fake `Aug 15, 2023` consultation, fake `5 Care Documents`, aur fake `Preventive Cardiology` tags!) aur **Profile Settings Hub ke links par** (`Terms & Privacy Policy` onboarding wizard kholta hai, `Support Center` Doctor Messages kholta hai, `Active Sessions: 2 active` kholne par `No active sessions found.` aata hai).

Isliye app abhi **production-ready bilkul nahi hai**.

---

## 2. Testing Coverage

- **Total discovered routes (`AppRoutes.routes`):** 93 named routes (+ 4 nested/non-registered page files = 97 total page/route entries; Phase 1 ne 96 page files count kiye the)
- **Total unique accessible screens manually visited in Phase 1:** 14
- **New screens & modals manually visited in Phase 2:** 14
  1. `Access History` (`/access-history`)
  2. `Share QR` bottom sheet (`/share-options`)
  3. `Security & Privacy` (`/profile-security-privacy`)
  4. `Privacy & Consents` onboarding Step 5 (`/privacy-consents` — opened via Terms & Privacy Policy!)
  5. `Messages / Live Chat` (`/live-chat` — opened via Support Center!)
  6. `Add Family Member` form (`/add-family-member-form`)
  7. `Dental Records` (`/dental-records`)
  8. `Vision Records` (`/vision-records`)
  9. `Doctor Profile` (`/doctor-profile`)
  10. `Book Appointment — Recipient` (`/book-appointment-recipient`)
  11. `Book Appointment — Consultation Type` (`/book-appointment-type`)
  12. `Book Appointment — Date & Time` (`/book-appointment-datetime`)
  13. `My Appointments` (`/my-appointments`)
  14. `Scan FAB popup + Android Camera launch` (`/insurance-camera-capture` handoff)
- **Additional Phase 2 checks:** Emergency Contact empty-form validation, SOS missing primary contact safety snackbar, cold app restart session persistence.
- **Total unique screens covered across Phase 1 + Phase 2:** **28**
- **Remaining untested screens (conditional/nested/auth/write flows):** ~65 routes (e.g., Auth/Signup wizard, OCR upload results, Financing/Treatment Offer screens, dependent detail views).

---

## 3. Test Results (Phase 2 Only — Phase 1 NOT double-counted)

- **PASS:** 11
- **FAIL (new confirmed bugs in Phase 2):** 8
- **BLOCKED:** 1 (`Closest Facility` Google Maps — on hold, API keys not configured)
- **NOT TESTED:** 4 (Full fresh Signup/Logout/OTP UI, full Health Onboarding edit/save roundtrip, complete Appointment booking/reschedule/cancel submission, live SOS dialer handoff)

---

## 4. Features Working Correctly (Phase 2 Verified)

1. **QR Access History (`/access-history`):** Real empty state (`No QR access events recorded yet.`), `Total QR Scans: 0`, `Granted Views: 0`, filters (`All | Granted | Blocked`), refresh button. (`p2_01_qr_access_history.png`)
2. **QR Share Options modal:** Cleanly opens `Share CareID QR` with `Share QR Image (PNG)` and `Share PDF (A4)` options without attaching private health records. (`p2_02_qr_share_options.png`)
3. **Emergency Contact Empty Validation:** Submitting empty form blocks save and shows inline red validation errors (`Contact name is required.` and `Mobile number is required`). (`p2_07b_ec_empty_validation.png`)
4. **SOS Safety (No Primary Contact):** Tapping SOS with 0 emergency contacts safely blocks dialing and shows red warning snackbar with `Contacts` button. (`p2_08_sos_no_primary.png`)
5. **Dental & Vision Records empty states:** Both open cleanly with correct category-specific empty copy (`No dental records found`, `No vision records found`). (`p2_11_dental_records.png`, `p2_12_vision_records.png`)
6. **Appointment Booking Wizard (Steps 1–3):**
   - Recipient picker (`Myself` / `Family Member`) works. (`p2_14_book_step1.png`)
   - Consultation Type loads real backend pricing (`testing | 5 min | $100.00`). (`p2_15_book_step2.png`)
   - Date & Time calendar queries live backend slots (`0 Slots Open | No available slots`) and keeps `Continue to Review` disabled. (`p2_16_book_step3_datetime.png`)
7. **Center Floating Scan FAB & Camera Handoff:** Opens `Upload Record` / `Scan Insurance Card` popup; tapping `Scan Insurance Card` launches the real Android Camera cleanly. (`p2_17_scan_fab.png`, `p2_18_add_insurance_method.png`)
8. **My Appointments (`/my-appointments`):** Clean tabs (`Upcoming (0) | Completed (0) | Cancelled (0)`), `0 Active`, empty state, `Find a Doctor`, `Book New Appointment`. (`p2_20_my_appointments_real.png`)
9. **Cold Restart Session Persistence:** Force-stopping and relaunching the app restores the authenticated session directly to Home Dashboard with real patient data (`testing`, `14/12/2001`, `AB+`). (`p2_21_after_restart.png`)

---

## 5. New Bugs Found (Phase 2)

### P2-Bug #1 — Doctor Profile par fake hardcoded Cardiology & Consultation data
- **Screen:** Doctor Profile (`/doctor-profile`) — `Dr. swagat prakash` (Oncology)
- **Severity:** **P1 — High** (Clinical misinformation)
- **Problem:** Patient ka 0 appointments aur 0 records hain, aur doctor Oncology specialist hai, phir bhi screen par dikh raha hai:
  - `MD, FACC • Oncology | Internal Medicine Specialist`
  - `Mount Sinai Hospital • Heart Center, Suite 400`
  - `Lic. #MD-90412 • Encrypted Partner Facility`
  - `Your Patient Relationship | CARE ID #8472-9901 | Last Consultation: Aug 15, 2023 | Annual Checkup`
  - `Synced Records: 5 Care Documents | 3 Notes • 2 Lab Reports`
  - `Primary Clinical Focus: Preventive Cardiology, Lipid Disorders, Hypertension Management, Cardiovascular Screening`
  - `View Shared Records (5)`
- **Steps to reproduce:** Doctor tab → `Medical (5)` → `View Profile` on `Dr. swagat prakash`.
- **Expected:** Doctor ka real backend data aur `No prior consultations / 0 shared records`.
- **Actual:** Hardcoded Cardiology template data.
- **Evidence:** `p2_13_doctor_profile.png`
- **Reproducibility:** 100%

### P2-Bug #2 — Profile Hub `Active Sessions: 2 active` vs `No active sessions found.`
- **Screen:** Profile Settings Hub → Security & Privacy (`/profile-security-privacy`)
- **Severity:** **P2 — Medium**
- **Problem:** Profile Hub par `2 active on Mobile & Web` likha hai, par andar jaane par `SESSION MANAGEMENT: No active sessions found.` dikhta hai (jabki user khud abhi logged in hai!).
- **Evidence:** `p2_03_profile_sec.png`, `p2_04_security_privacy.png`
- **Reproducibility:** 100%

### P2-Bug #3 — Security & Privacy par fake `Last changed 3 months ago`, `Fingerprint: Set`, aur `Face ID` (Android par)
- **Screen:** Security & Privacy (`/profile-security-privacy`)
- **Severity:** **P2 — Medium**
- **Problem:** Account 1 din pehle bana hai phir bhi `Change PIN | Last changed 3 months ago`, `Fingerprint | Set`, `Face ID` (Android phone par), aur `Vault Protection: High (military-grade encryption)` hardcoded dikh rahe hain.
- **Evidence:** `p2_04_security_privacy.png`
- **Reproducibility:** 100%

### P2-Bug #4 — `Terms & Privacy Policy` galat screen (Onboarding Step 5 of 6) kholta hai
- **Screen:** Profile Settings Hub → `Terms & Privacy Policy`
- **Severity:** **P2 — Medium**
- **Problem:** Read-only legal policy page ke bajay onboarding ka `Step 5 of 6: Your privacy & consents` screen khul jaata hai, aur top bar par koi visible Back button bhi nahi hai.
- **Evidence:** `p2_05_terms_privacy.png`
- **Reproducibility:** 100%

### P2-Bug #5 — `Support Center` galat screen (`Messages / Live Chat`) kholta hai
- **Screen:** Profile Settings Hub → `Support Center | 24/7 dedicated medical help`
- **Severity:** **P2 — Medium**
- **Problem:** Support Center tap karne par Doctor Messages (`/live-chat`) khulta hai, koi real Support/Help screen nahi.
- **Evidence:** `p2_06_support_center.png`
- **Reproducibility:** 100%

### P2-Bug #6 — Red Emergency snackbar saari screens par stuck rehta hai
- **Screen:** Emergency Center → Doctor Profile → Book Appointment Step 1 & Step 2
- **Severity:** **P2 — Medium**
- **Problem:** `No primary emergency contact is configured. Add one in Emergency Contacts.` snackbar Emergency Center se nikalne ke baad bhi dusre screens par chipka rehta hai aur bottom nav bar / action buttons ko cover karta hai (Sirf cold restart ke baad hata).
- **Evidence:** `p2_08_sos_no_primary.png`, `p2_13_doctor_profile.png`, `p2_14_book_step1.png`, `p2_15_book_step2.png`
- **Reproducibility:** 100%

### P2-Bug #7 — `Add Family Member` form par US-specific `SSN (Last 4)` field
- **Screen:** `Add Family Member` (`/add-family-member-form`)
- **Severity:** **P3 — Low**
- **Problem:** India (`+91`) account ke liye `SSN (Last 4)` label dikh raha hai.
- **Evidence:** `p2_09_dental_records.png` (UI dump)
- **Reproducibility:** 100%

### P2-Bug #8 — Minor copy/step inconsistencies across Booking & Records
- **Screens:** `Dental Records`, `Vision Records`, `Book Appointment Step 2`, `Add Emergency Contact`
- **Severity:** **P3 — Low**
- **Problem:**
  1. `Dental Records` aur `Vision Records` par `Lab Reports` / `Immunizations` filter chips copy-pasted hain (aur `Last Sync: 12m ago` hardcoded hai).
  2. `Book Appointment` Recipient ke baad `Consultation Type` par `STEP 1 OF 4` dikhta hai aur do verified badges (`Care ID Verified Provider` + `Verified Provider`) repeat hote hain.
  3. `Add Emergency Contact` validation mein ek error ke end mein `.` hai aur dusre mein nahi.
- **Evidence:** `p2_11_dental_records.png`, `p2_12_vision_records.png`, `p2_15_book_step2.png`, `p2_07b_ec_empty_validation.png`
- **Reproducibility:** 100%

---

## 6. Existing Bugs Still Present (from Phase 1)

- **Bug #1 (P1):** `Medical Information` par fake `Dr. Julian Vance`.
- **Bug #2 (P1):** `Medical Information` par fake `VACCINATION STATUS: Up-to-date | Verified Digital Record`.
- **Bug #3 (P1):** `Record Details` top-right avatar par patient ki photo ke bajay stock doctor photo.
- **Bug #4–#6 (P2):** Onboarding fields missing on `Medical Information`; fake `Today, 10:45 AM`; fake `Last Sync: 12m ago` (confirmed on `Dental Records` & `Vision Records` too).
- **Bug #7–#8 (P2):** Hardcoded `v3.4.2 (Production)` on Profile Hub (re-confirmed in `p2_03_profile_sec.png`); misleading `Family Vault Active` & `HIPAA Compliant` badges.
- **Bug #9–#10 (P3):** Emergency Center rotated/oversized photo + `+ +` button + repeated `GOOGLE_PLACES_API_KEY` error (re-confirmed in `p2_08_sos_no_primary.png`); Pet Records `Stored in PostgreSQL DB` text.

---

## 7. Important Flows Tested (Phase 2 Status)

| Flow | Result | Evidence |
|---|---|---|
| Signup (Fresh UI) | **NOT TESTED** | Existing session preserved |
| Login & Cold Restart Session Persistence | **PASS** | `p2_21_after_restart.png` |
| Health Onboarding (Full Edit/Save UI) | **NOT TESTED** | Non-destructive rule |
| Profile / Security & Privacy | **FAIL** | `p2_03_profile_sec.png`, `p2_04_security_privacy.png` |
| Terms & Privacy / Support Center | **FAIL** | `p2_05_terms_privacy.png`, `p2_06_support_center.png` |
| Medical / Dental / Vision Records (Read) | **FAIL** (copy/fake sync) | `p2_11_dental_records.png`, `p2_12_vision_records.png` |
| Prescriptions & Lab Reports (with records) | **NOT TESTED** | Account has 0 records |
| Doctor Profile | **FAIL** (P1 fake data) | `p2_13_doctor_profile.png` |
| Appointments (Booking Steps 1–3, My Appointments) | **PASS** | `p2_14`–`p2_16`, `p2_20` |
| Family (`Add Family Member` form) | **PASS** (P3 SSN note) | `p2_09_dental_records.png` |
| QR Access History & Share Modal | **PASS** | `p2_01`, `p2_02` |
| Insurance Camera Handoff | **PASS** | `p2_17`, `p2_18` |
| Emergency Center (Validation + SOS Safety) | **PASS** (sticky snackbar bug) | `p2_07b`, `p2_08` |
| Closest Facility Google Maps | **BLOCKED** | API keys missing (on hold) |

---

## 8. Top Priority Bugs (Combined Phase 1 + Phase 2)

1. **P1:** `Doctor Profile` par fake `Mount Sinai`, `Aug 15, 2023`, `5 Care Documents`, `Preventive Cardiology` (P2-Bug #1)
2. **P1:** `Medical Information` par fake `Dr. Julian Vance` & fake `Vaccination Up-to-date` (Phase 1 Bugs #1–#2)
3. **P1:** `Record Details` top-right avatar par wrong stock doctor photo (Phase 1 Bug #3)
4. **P2:** `Active Sessions` count mismatch (`2 active` vs `No active sessions found.`) & fake PIN/biometric claims (P2-Bugs #2–#3)
5. **P2:** `Terms & Privacy Policy` & `Support Center` opening wrong screens (P2-Bugs #4–#5)
6. **P2:** Persistent Emergency snackbar sticking across navigation (P2-Bug #6)
7. **P2:** Hardcoded `v3.4.2 (Production)`, `Today, 10:45 AM`, `Last Sync: 12m ago` (Phase 1 Bugs #5–#7)

---

## 9. Production Readiness Verdict

- **Is registration working?** `NOT TESTED` (UI logout nahi kiya).
- **Is login & restart persistence working?** **PASS**.
- **Is onboarding working?** `NOT TESTED` (UI roundtrip; DB persistence confirmed in Phase 1).
- **Is patient profile accurate?** **FAIL** (hardcoded security/session/version/medical data).
- **Are clinical records & doctor profiles accurate?** **FAIL** (`Doctor Profile` aur `Medical Information` par fake hardcoded clinical details).
- **Are appointments working?** Booking Steps 1–3 & My Appointments **PASS** (write booking safely not submitted).
- **Is Emergency Center safe?** Missing primary contact safety **PASS**; Maps **BLOCKED**.
- **Are all accessible screens tested?** **28 / ~97** unique routes manually covered across Phase 1 + Phase 2; baaki nested/conditional screens abhi untested hain.
- **Is the app production-ready?** **Nahi.** P1 fake clinical data bugs (`Doctor Profile`, `Medical Information`, wrong avatar) aur wrong navigation links (`Terms`, `Support`, `Active Sessions`) fix hona zaroori hai.
