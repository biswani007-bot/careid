# CareID Patient App — Complete Manual Testing Report

**Date:** 2026-12-15  
**Device:** Physical Android `0025565BN000479` (`A001T`, `1080x2392`, density 420 / override 375)  
**Package:** `com.example.care_id_doctor_app` (`versionName=1.0.0`, `versionCode=1`)  
**Backend:** Local Docker integration API (`http://127.0.0.1:3001/api/v1` via `adb reverse tcp:3001 tcp:3001`, HTTP `200 OK`)  
**Test Account:** Synthetic patient `testing` (`PT-1797256129611`, `+919876543210`, left cleanly logged in with 0 leftover test emergency contacts)  
**Evidence Folder:** `D:\careid\audit_reports\patient_app_full_e2e_evidence` (plus earlier folders)  
**Mode:** TESTING-ONLY (koi source code edit, bug fix, DB reset, ya production change nahi; koi real emergency call ya real booking nahi)

---

### 1. Overall App Condition

CareID Patient App ka core experience **stable hai aur crash nahi hota**. Physical Android par **Logout → Country Code Picker (`India +91`) → OTP (`123456`) → Home Dashboard**, **Cold Restart Session Persistence**, **Emergency Contact Add → Save → SOS 3-second Countdown → Cancel → Delete (DB verified 0 remaining)**, **Booking Wizard Steps 1–3 (live slots)**, **Insurance Financing Hub**, **Family Management**, **Pet Registration**, **QR Sharing & Access History**, aur **Camera launch** sab smoothly kaam kar rahe hain.

Lekin app mein **kuch serious fake/hardcoded clinical data bugs** aur **wrong navigation links** abhi bhi maujood hain — sabse bade issues **`Doctor Profile`**, **`Medical Information`**, aur **`Records` avatar** par hain. Isliye abhi yeh **production-ready nahi hai**.

---

### 2. Testing Coverage

- **Total named routes discovered (`AppRoutes.routes`):** 93 (+ 4 nested/non-registered page files = **97 total entries**)
- **Total unique screens / modals / dialogs manually tested on physical Android:** **41** (~42.3% of all 97 route entries; remaining routes are conditional record-detail/document/OCR/financing-step/dependent-detail screens that require pre-existing clinical records, insurance cards, treatment offers, or linked family/pet records to open).
- **Blocked:** 1 (`Closest Facility` live Google Maps — API keys missing, on hold)
- **Unreachable / Conditional without seed records or external keys:** ~55 routes (see Section 12).
- **Status note:** Is report mein hum **honestly** report kar rahe hain — conditional screens jinhe bina fake data banaye nahi khola ja sakta unhe PASS nahi likha gaya hai.

---

### 3. Testing Results (Consolidated Physical Android Checks)

- **Total evaluated checks:** 54
  - **Passed:** 30
  - **Failed (confirmed bugs):** 19 (10 previous + 9 newly found/expanded)
  - **Blocked:** 1 (`Closest Facility` Google Maps)
  - **Not tested (require real files/seed data/external config):** 4

---

### 4. Features Working Properly

1. **Auth, Country Picker & OTP Login Roundtrip (`PASS`):**
   - `Log Out` confirmation dialog cleanly signs out to `Welcome Back` (`/login`).
   - International searchable Country Picker (`India +91`) works smoothly.
   - Empty validation works on both `Login` and `Create Account` (har field ka clear inline error).
   - `Account Recovery` (`/account-recovery`) opens cleanly.
   - `OTP Verification` (`/login-otp`) 6-digit boxes, live countdown timer (`00:52`), aur test OTP `123456` se Home Dashboard login cleanly kaam karta hai.
2. **Cold Restart Session Persistence (`PASS`):** Force-stop + relaunch ke baad session bina logout hue Home Dashboard par restore hota hai.
3. **Emergency Contact Full CRUD + SOS Countdown & Cancel (`PASS`):**
   - Empty form validation works (`Contact name is required.`, `Mobile number is required`).
   - Missing primary contact par SOS tap karne se red warning aata hai aur koi call nahi lagti.
   - Synthetic contact (`QATesty9000011111`, `+919000011111`, `Spouse`, `PRIMARY`) save hua, keyboard overlap nahi hua.
   - **SOS tap karne par exact 3-second countdown modal (`Contact`, `Number`, bold red `3`, `CANCEL`) aaya** aur `CANCEL` / back press karne se call immediately ruk gayi.
   - `Remove Emergency Contact?` confirmation se contact delete hua aur PostgreSQL DB mein `remaining_ec = 0` verify hua.
4. **Home Dashboard & Digital ID (`PASS`):** Real patient details (`testing`, `14/12/2001`, `AB+`, `Member since Dec 2026`, real photo) aur QR Sharing cleanly khulte hain.
5. **QR Sharing & Access History (`PASS`):** Live QR status (`Active & Encrypted`, `Expires: 15 Dec 2026`), `Share CareID QR` bottom sheet (PNG/PDF), aur `Access History` empty state sab sahi hain.
6. **Doctors & Booking Wizard Steps 1–3 (`PASS`):** Live providers (`All: 10`, `Medical: 5`), recipient picker (`Myself`/`Family`), consultation type (`testing | 5 min | $100.00`), live December 2026 calendar (`0 Slots Open`), aur `My Appointments` tabs cleanly work karte hain.
7. **Insurance Financing Hub (`PASS`):** `Treatment Financing` (`6 Plans`, `0 Pending`), `Treatment Offers`, `Offer History`, `Payment Options`, aur `Cash Discount Requests` (live hospitals list) sab smoothly open hote hain.
8. **Family Management & Pet Records (`PASS`):** Family Dashboard, Consent & Requests, Family Member List, Add Family Member form, Pet Records, Add Companion form (with validation) sab bina crash ke khulte hain.
9. **Camera Handoff (`PASS`):** Center Scan FAB se `Upload Record` aur `Scan Insurance Card` dono real Android Camera cleanly launch karte hain.

---

### 5. All Confirmed Bugs (Consolidated — Simple Hinglish)

| # | Severity | Screen | Problem | Status vs Previous | Evidence |
|---|---|---|---|---|---|
| 1 | **P1 — High** | `Doctor Profile` | Oncology doctor (`Dr. swagat prakash`) par fake hardcoded Cardiology data (`Mount Sinai Hospital`, `Aug 15, 2023`, `5 Care Documents`, `Preventive Cardiology`, `View Shared Records (5)`). | STILL PRESENT | `p2_13_doctor_profile.png` |
| 2 | **P1 — High** | `Medical Information` | Fake hardcoded `PRIMARY PHYSICIAN: Dr. Julian Vance | Endocrinology Specialist`. | STILL PRESENT | `07b_health_profiles.png` |
| 3 | **P1 — High** | `Medical Information` | 0 vaccinations hone ke bawajood fake `VACCINATION STATUS: Up-to-date | Verified Digital Record`. | STILL PRESENT | `07b_health_profiles.png` |
| 4 | **P1 — High** | `Record Details` | Top-right avatar par patient ki real photo ke bajay `Dr. Julian Vance` ki stock doctor photo. | STILL PRESENT | `05_records_tab.png` |
| 5 | **P2 — Medium** | `Home Dashboard` | `Click here to invite your provider to CareID` sirf `Provider invitation sheet opening...` snackbar dikhata hai — **koi sheet nahi khulti**. | **NEW** | `f_01_invite_provider.png` |
| 6 | **P2 — Medium** | `Home Dashboard` | 0 emergency contacts hone ke bawajood Digital Health ID card par **`ICE Active`** badge dikhta hai. | **NEW** | `f_00_initial.png` |
| 7 | **P2 — Medium** | `Profile Hub` / `Security` | `Active Sessions` hub par `2 active on Mobile & Web` likha hai, andar `No active sessions found.` aata hai. | STILL PRESENT | `p2_03_profile_sec.png`, `p2_04_security_privacy.png` |
| 8 | **P2 — Medium** | `Security & Privacy` | Fake `Last changed 3 months ago`, `Fingerprint: Set`, `Face ID` (Android par), aur `Vault Protection: High (military-grade)`. | STILL PRESENT | `p2_04_security_privacy.png` |
| 9 | **P2 — Medium** | `Profile Settings Hub` | `Terms & Privacy Policy` read-only policy ke bajay onboarding Step 5 (`Your privacy & consents`) kholta hai (no top Back button). | STILL PRESENT | `p2_05_terms_privacy.png` |
| 10 | **P2 — Medium** | `Profile Settings Hub` | `Support Center` doctor Messages (`/live-chat`) kholta hai, real Support/Help nahi. | STILL PRESENT | `p2_06_support_center.png` |
| 11 | **P2 — Medium** | `Profile Settings Hub` | `Consent Management` dedicated screen ke bajay `Security & Privacy` kholta hai. | **NEW** | `f_10_consent_mgmt.png` |
| 12 | **P2 — Medium** | `Profile Settings Hub` | `EN → ESP` Spanish toggle **aadha translate** karta hai (`Account Settings`, `Personal Information`, `Edit Profile`, `Card Active`, etc. English mein rehte hain). | **NEW** | `f_09_lang_esp.png` |
| 13 | **P2 — Medium** | `Emergency Center` | Missing-contact red snackbar doosri screens par navigation ke baad bhi stuck rehta hai. | STILL PRESENT | `p2_08`, `p2_13`, `p2_14`, `p2_15` |
| 14 | **P2 — Medium** | `Medical Information` | DB mein saved `height_cm` (`167.6`) aur `weight_kg` (`75`) screen par nahi dikh rahe; fake timestamp `Today, 10:45 AM`. | STILL PRESENT | `07b_health_profiles.png` + DB |
| 15 | **P2 — Medium** | `Profile Hub` | Galat version/environment `v3.4.2 (Production)` (actual APK `1.0.0`, local API). | STILL PRESENT | `02b_profile_hub_bottom.png` |
| 16 | **P2 — Medium** | `Medical / Dental / Vision Records` | Hardcoded `Last Sync: 12m ago`; `My Health Records` & `Pet Records` par misleading `Family Vault Active` & `HIPAA Compliant` badges. | STILL PRESENT | `05_records_tab.png`, `p2_11`, `p2_12` |
| 17 | **P3 — Low** | `Offer History` | Regular patient screen ke header mein **`Demo | Toggle`** debug button visible hai. | **NEW** | `f_07c_offer_history.png` |
| 18 | **P3 — Low** | `Emergency Center` | Photo 90° ghoomi + oversized; `+ + Add Emergency Contact` duplicate plus; raw `GOOGLE_PLACES_API_KEY` error do baar. | STILL PRESENT | `04_emergency_top.png`, `04b_emergency_mid.png` |
| 19 | **P3 — Low** | `Pet / Family / Booking / Login` | Pet Records mein `Stored in PostgreSQL DB` & 3 Add Pet buttons; `Add Pet` default species `Avian (Bird)`; `Add Family Member` mein US-specific `SSN (Last 4)`; `Book Appointment` step number off-by-one (`STEP 1 OF 4` on Step 2); `Dental/Vision` mein copy-pasted `Lab Reports/Immunizations` chips; `Cash Discount` raw enums (`HOSPITAL`, `CLINIC`, `SPECIALTY_CENTER`); `Login` par old word `vault`. | PARTIAL NEW | Multiple screenshots |

---

### 6. Previous Bugs Status

Saare 18 pichle reported bugs **STILL PRESENT** hain (testing-only task hone ke kaaran koi code fix nahi kiya gaya tha).

---

### 7. New Bugs Found in This Complete Pass

1. `Click here to invite your provider to CareID` sirf snackbar dikhata hai, sheet open nahi hoti.
2. Home Digital Health ID par 0 emergency contacts ke bawajood **`ICE Active`** dikhta hai.
3. `Consent Management` bhi `Security & Privacy` screen kholta hai.
4. `EN → ESP` Spanish translation adhoori hai.
5. `Offer History` screen par patient ko **`Demo | Toggle`** dikh raha hai.
6. `Add Pet` default species `Avian (Bird)`.
7. `Cash Discount Requests` par raw enum filter labels (`HOSPITAL`, `CLINIC`, `SPECIALTY_CENTER`).
8. `Account Recovery` par `+1` country code selector clickable nahi dikha UI dump mein.
9. `Login` screen par purani wording `Don't have a vault?`.

---

### 8. Complete Feature Testing Status

| Module | Result |
|---|---|
| Authentication (Login, Country Picker, OTP, Logout, Recovery, Create Account validation) | **PASS** (full new-account submit/onboarding write flow not executed to avoid polluting DB) |
| Home Dashboard | **FAIL** (Invite Provider dead link + `ICE Active` badge mismatch) |
| Patient Profile & Personal Details | **PARTIAL** (Personal Details PASS; Hub version wrong; Spanish incomplete) |
| Medical Information | **FAIL** (P1 fake doctor, fake vaccination, missing DB fields, fake timestamp) |
| Medical / Dental / Vision Records (Empty/Read) | **FAIL** (P1 wrong avatar, hardcoded `Last Sync`, copy-pasted chips, wrong badges) |
| Prescriptions & Lab Reports (with real files) | **NOT TESTED** (0 records on account) |
| Doctors & Appointments (Discovery, Profile, Booking Steps 1–3, My Appointments) | **FAIL** (P1 fake data on `Doctor Profile`; Booking Steps 1–3 & My Appointments PASS) |
| Family Management | **PASS** (P3 US `SSN (Last 4)` note) |
| Pet Records | **PASS** (P3 `Stored in PostgreSQL DB`, 3 Add buttons, `Avian` default) |
| Insurance & Financing Hub | **PASS** (P3 `Demo Toggle` on Offer History, raw enum labels) |
| Emergency Center | **PASS** (CRUD + SOS 3s countdown + cancel + DB cleanup PASS; Maps `BLOCKED`; P3 visual bugs) |
| QR & Digital ID | **PASS** |
| Notifications | **PASS** |
| Security & Settings | **FAIL** (`Active Sessions` mismatch, fake PIN/biometrics, wrong links for Terms/Support/Consent) |

---

### 9. Data Saving and Backend Problems

- Backend health, auth/OTP, PostgreSQL profile persistence, emergency contact add/delete persistence (`remaining_ec = 0`), doctor list, live appointment slots, QR token status, aur financing catalogs **bilkul sahi sync ho rahe hain**.
- **Lagbhag saari badi galatiyan frontend hardcoded/mock UI text aur wrong route mappings** ki hain.

---

### 10. UI/UX Problems

- Profile photo 90° ghoomi hui hai (EXIF orientation issue) aur Emergency Center par bahut badi dikhti hai.
- Floating Scan QR button scroll karte waqt niche ke text ko overlap karta hai.
- `Emergency Center` snackbar screens badalne par bhi stuck rehta hai.
- `Profile Hub` right card (`Records | 0`) right edge se halka clip hota hai.

---

### 11. Security and Privacy Findings

- **P1 Privacy/Identity Display Issue:** `Record Details` screen ke top-right avatar par patient ki photo ke bajay stock doctor photo dikh rahi hai.
- **P2 Misleading Security Claims:** `Security & Privacy` screen bina real verification ke `Vault Protection: High (military-grade encryption)`, `Fingerprint: Set`, aur `Last changed 3 months ago` dikha rahi hai.
- No real unauthorized cross-patient data leakage observed in the tested empty-account flows.

---

### 12. Features That Could Not Be Tested

1. **Closest Facility live Google Maps (`BLOCKED`):** Android Maps SDK key aur backend `GOOGLE_PLACES_API_KEY` configured nahi hain (feature ON HOLD).
2. **Record/Document/Prescription Detail & OCR Viewer screens (`NOT TESTED` — conditional):** Test account par 0 uploaded documents / prescriptions / lab reports hain.
3. **Full New Patient Account Creation + Onboarding Save/Reload (`NOT TESTED`):** DB mein extra account na banane aur existing test profile ko overwrite na karne ke liye sirf validation tak verify kiya gaya.
4. **Live Appointment Confirmation / Reschedule / Cancel & Financing Application Submit (`NOT TESTED`):** Real/synthetic write booking complete nahi ki gayi.

---

### 13. Bugs to Fix First

**P1 — High (Fix Immediately):**
1. `Doctor Profile`: fake `Mount Sinai`, `Aug 15, 2023`, `5 Care Documents`, `Preventive Cardiology`, `View Shared Records (5)` hatao.
2. `Medical Information`: fake `Dr. Julian Vance` aur fake `VACCINATION STATUS: Up-to-date | Verified Digital Record` hatao.
3. `Record Details`: top-right avatar ko patient ki real photo se connect karo.

**P2 — Medium (Fix Next):**
4. `Profile Hub` / `Security & Privacy`: `Active Sessions` mismatch, fake `Last changed 3 months ago`, `Fingerprint: Set`, `Face ID` (Android), aur `Vault Protection: High`.
5. Wrong links: `Terms & Privacy Policy`, `Support Center`, `Consent Management`.
6. `Home`: dead `Invite Provider` link + fake `ICE Active` badge when 0 contacts.
7. `Emergency Center`: sticky red snackbar.
8. `Profile Hub`: wrong version `v3.4.2 (Production)` + incomplete Spanish translation (`EN/ESP`).
9. `Medical Information`: missing `Height`/`Weight`/onboarding fields + fake `Today, 10:45 AM`.
10. `Records`: hardcoded `Last Sync: 12m ago` + misleading `Family Vault Active` / `HIPAA Compliant` badges.

**P3 — Low (Polish):**
11. `Offer History`: `Demo | Toggle` button.
12. `Emergency Center`: photo orientation/size, `+ +` text, duplicate `GOOGLE_PLACES_API_KEY` message.
13. `Pet Records`: `Stored in PostgreSQL DB`, 3 Add buttons, `Avian (Bird)` default.
14. `Family` / `Booking` / `Cash Discount` / `Login` minor copy & enum cleanup.

---

### 14. Final Verdict

- **Is signup working?** Form & validation **PASS**; end-to-end new account DB submit **NOT VERIFIED**.
- **Is OTP working?** **PASS** (real device par `123456` se login verified).
- **Is login & logout working?** **PASS** (logout, country picker, OTP re-login, cold restart persistence verified).
- **Is onboarding working?** **NOT VERIFIED** (full UI save/reload; DB fields confirmed present).
- **Is profile editing working?** **PARTIAL** (Personal Details real data & DB sync PASS; Hub/Medical Info par hardcoded bugs).
- **Are medical records working?** **PARTIAL** (empty states & Camera launch PASS; P1 wrong avatar, hardcoded `Last Sync`, wrong badges; uploaded document viewer **NOT VERIFIED**).
- **Are prescriptions working?** **NOT VERIFIED** (0 records on test account).
- **Are appointments working?** **PARTIAL** (Find Doctors, Booking Steps 1–3, My Appointments PASS; Doctor Profile P1 fake data; booking submit **NOT VERIFIED**).
- **Is family sharing working?** **PARTIAL** (Dashboard, Consent & Requests, List, Add Form PASS; linked member data sharing **NOT VERIFIED**).
- **Is Emergency Center working?** **PASS (core CRUD + SOS countdown/cancel)**; Maps **BLOCKED**; sticky snackbar & P3 photo/copy bugs.
- **Are settings working?** **FAIL** (wrong links, fake session/PIN/biometric values, wrong version, partial Spanish).
- **Is the app production-ready?** **Nahi (Not Production Ready).** P1 fake clinical data aur wrong navigation links fix hone ke baad hi production consider karein.
