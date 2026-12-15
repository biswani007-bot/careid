# CareID Admin Web — Full-Desktop Manual E2E Verified Report

**Date:** 15 December 2026  
**Environment:** Local Docker Integration (`http://localhost:5174` / API `http://localhost:3001/api/v1` / PostgreSQL `careid_integration_db`)  
**Mode:** TESTING-ONLY (Koi source code edit, bug fix, DB reset, ya real record deletion nahi kiya gaya)  
**Synthetic Test Marker:** `QA-ADMIN-E2E-20261215`  
**Overall Test Status:** **COMPLETE** (Saare core aur secondary Admin Web pages actual browser se test kiye gaye; `/admin/reports` renderer freeze ki wajah se `FAIL`)  
**Production Readiness Verdict:** **NOT READY** (1 P0 renderer freeze + kai P1 data/API/security bugs present hain)

---

## A. Test Environment & Viewport Details

| Component | Status | Detail |
|---|---|---|
| `careid-integration-admin-web` | Healthy | `127.0.0.1:5174->80/tcp` |
| `careid-integration-backend` | Healthy | `127.0.0.1:3001->3000/tcp` |
| `careid-integration-postgres` | Healthy | `127.0.0.1:5433->5432/tcp` (`careid_integration_db`) |
| `careid-integration-doctor-web` | Healthy | `127.0.0.1:5173->80/tcp` |
| `careid-integration-clamav` | Healthy | `3310/tcp, 7357/tcp` |
| Configured Browser Viewport | `1920x1080` | `page.viewportSize()` har step par `1920x1080` confirm hua |
| Measured Authenticated DOM Box | `1158.4 x 722.4` | Left sidebar `280px` + Main content area `878.4px` (isi wajah se kai wide tables right side par clip hui) |

> **Security Note:** Is report me koi password, OTP, ya JWT token store/print nahi kiya gaya hai.

---

## B. Executive Summary (Simple Hinglish)

Is full-desktop manual E2E pass me humne CareID Admin Web ke **saare accessible modules**, **5 real Create/Edit/Verify/Approve workflows** (`Users`, `Patients`, `Doctors`, `Veterinary Doctors`, `Facilities`), **PostgreSQL persistence verification**, aur **previous bugs ki independent reverification** complete ki.

### Kya sahi chal raha hai?
- **5/5 CRUD Workflows Backend & DB me save ho rahe hain:** User create + manual `Verify Account`, Patient create, Doctor create + `Approve Registration`, Veterinary Doctor create + edit, aur Facility create + edit — sabhi `QA-ADMIN-E2E-20261215` records PostgreSQL me confirm hue.
- **Form validations kaam kar rahe hain:** Users, Patients, Doctors, Vet Doctors, aur Facilities ke create forms empty submit par proper validation errors dikhate hain.
- **Pichla "missing sidebar" bug FALSE POSITIVE nikla:** `/admin/veterinary-doctors`, `/admin/facilities`, aur `/admin/referrals` teeno par left sidebar (`280px`) clearly visible aur usable hai.
- **Secondary modules clean load hue:** `Financing`, `CMS`, `Legal` (`Privacy Policy` & `Terms`), `Support`, `Chat Oversight`, `Settings` (mostly), aur `Pet Vault` properly open hue.

### Sabse bade confirmed bugs (jo fix hone chahiye)
1. **P0 — `/admin/reports` browser tab freeze kar deta hai** (`EVAL_ISOLATED_TIMEOUT`, `InteractiveNodes: 0`).
2. **P1 — `/admin/consultation-management` par HTTP 500 API crash:** `GET /api/v1/admin/safety-holds/categories?page=1&limit=10` DB foreign-key error (`P2003`) deta hai.
3. **P1 — `Export PDF` (`/admin/reports/referral-activity`) tab ko block kar deta hai** aur koi file download nahi hoti.
4. **P1 — Login page par security/auth issues:** `#admin-password` pre-filled mila (length 10), aur login se pehle hi 3 `401 Unauthorized` API calls fire hoti hain.
5. **P1 — Fake/Misleading Facility Status:** Newly created `PENDING` facility (`0` suites) par UI `"Active & Accredited"`, `"Verified Facility"`, `"HQ Verified"`, aur hardcoded `"94% Utilization"` dikhata hai.
6. **P1 — Cross-module KPI & Search Bugs:**
   - `Users` me **name se search** (`QA-ADMIN-E2E-20261215`) `"No Users Found"` deta hai, jabki email se search par mil jata hai.
   - `Users` `PENDING` KPI `0` dikhta hai jabki 871 users ka `account_verification_status` DB me `PENDING` hai.
   - `Doctors` KPI `0 DOCTOR role accounts` dikhata hai jabki DB me 59 `DOCTOR` role rows hain.
   - `Patients` details page par `Primary Address` `"Not provided (Pending Onboarding)"` dikhta hai chahe create form me address bhara gaya ho.
   - `Capacity Monitor` naye clinic (`0` mapped doctors) ke liye simulated `4 doctors / 25 / 40 (63%)` dikhata hai.

---

## C. Previous Sidebar Bug — Independent Reverification

| Route | Left Sidebar Visible? | Alternate Header / Hamburger? | Verdict |
|---|---|---|---|
| `/admin/veterinary-doctors` | **YES** (`280px`, usable) | Standard top header, NO hamburger | **FALSE POSITIVE** (sidebar maujood hai; sirf table overflow/clipping hai) |
| `/admin/facilities` | **YES** (`280px`, usable) | Standard top header, NO hamburger | **FALSE POSITIVE** (sidebar maujood hai; sirf table overflow/clipping hai) |
| `/admin/referrals` | **YES** (`280px`, submenu expand hota hai) | Alternate `Referral Management` top banner sidebar ke **saath** aata hai aur uske items wrap hote hain | **FALSE POSITIVE** (sidebar missing nahi hai; sirf alternate banner layout bug hai) |

---

## D. PostgreSQL Baseline Counts vs UI KPI Verification

| Metric | PostgreSQL Baseline | UI Value Observed | Match? / Explanation |
|---|---:|---:|---|
| Users Total | `875` | `875` | MATCH |
| Users `status = ACTIVE / BLOCKED` | `874` / `1` | `874` Active / `1` Inactive | MATCH |
| Users `account_verification_status = PENDING / VERIFIED` | `871` / `4` | KPI `PENDING: 0`, row badges `Pending` | **MISMATCH (BUG):** KPI `users.status = 'PENDING'` (0) check kar raha hai, jabki row badge `account_verification_status` dikha raha hai. |
| `patient_profiles` Total | `692` (`ACTIVE: 6`, `COMPLETED: 666`, `DRAFT: 19`, `INACTIVE: 1`) | Dashboard: `692` | MATCH (Dashboard `patient_profiles` count karta hai) |
| Users with `PATIENT` role | `770` | Patients Directory (before create): `776` (after create: `777`) | **MISMATCH:** Dashboard (`692`) vs Patients Directory (`777`) alag queries use kar rahe hain (`patient_profiles` vs patient user accounts). |
| `doctor_profiles` Active | `81` (`VERIFIED: 10`, `PENDING: 69`, `SUSPENDED: 2`) | Doctors Directory: `81` (before create), `82` (after create); Dashboard: `10` verified | MATCH (Profile counts exact match) |
| `DOCTOR` role accounts | `59` (+ `DOCTOR_VET: 1`, `VETERINARIAN: 22`) | Doctors KPI subtext: `0 DOCTOR role accounts` | **MISMATCH (BUG):** Backend/UI mapping galat `0` dikha rahi hai. |
| Veterinary Doctors (`VETERINARY_MEDICINE`) | `30` | Vet Doctors page: `30` | MATCH |
| Facilities Active | `20` (`VERIFIED: 3`, `PENDING: 17`) | Facilities page: `20` (`3` Active Campuses, `17` Pending) | MATCH |
| Pets Total | `14` | Pet Vault: `14` | MATCH |
| Medical Records Active | `139` (total `216`, `77` soft-deleted) | Health Records: `142` (`104` Med + `19` Dental + `19` Vision) | Minor difference (+3 vault docs included) |
| Patient Referrals | `18` | Referral Activity: `18` (`13` Pending, `5` Accepted) | MATCH |
| `permissions` table | `0` | Roles matrix uses `ROLE_MATRICES` settings | DB table khali hai (`GET /admin/permissions` call nahi hota) |
| `ocr_verifications` / `ocr_documents` | `27` / `0` | OCR Queue: `72` Pending (sidebar `98`), Analytics: `24` approved / `2` rejected, Reports OCR: `0` rejected | **MISMATCH:** Multiple OCR pages alag sources/counts use kar rahe hain. |

> **Note:** Database ke `doctor_profiles.clinical_practice_type` me 13 purane synthetic test values (`IN_USE_TEST_*`, `PROBE_409_89782`) bhi pade hue hain jo Settings → Clinical Practice Types me dikhte hain.

---

## E. Actual CRUD Workflows & PostgreSQL Persistence Verification

Saare synthetic test records `QA-ADMIN-E2E-20261215` marker ke saath browser UI se banaye gaye aur PostgreSQL me confirm kiye gaye:

| Module | UI Action Tested | Result | DB Verified Record (Non-Sensitive IDs) |
|---|---|---|---|
| **Users** | Empty validation + Create (`+16505557901` — `+16505559901` par 409 collision tha) + Reload + Manual `Verify Account` | **PASS** (Search by name bug mila) | `user`: `91d53a64-f4cb-4a2c-bdf4-f3b9dcf3f540` (`qa.admin.e2e.user.20261215@careid.test`), `ACTIVE`, `VERIFIED` |
| **Patients** | Empty validation + Create (`+16505557902` — `9902` par 409 tha) + Search + Details + Reload | **PASS** (`Primary Address` bug mila) | `user`: `ff1a299a-b0eb-405e-8eb9-4871743ea687` / `patient_profile`: `59bee648-5e06-45d4-873e-d2d1092f49f5`, `DRAFT`, `PENDING` |
| **Doctors** | Empty validation + Create (`+16505559903`) + Reload + `Approve Registration` | **PASS** (`0 DOCTOR role accounts` KPI bug + low-contrast button) | `doctor_profile`: `c49545e2-d982-4c95-81a1-ab0360fbc263` (`qa.admin.e2e.doctor.20261215@careid.test`), `HUMAN_HEALTHCARE`, `VERIFIED` |
| **Veterinary Doctors** | Empty validation + Create (`+16505557904` — `9904` par 409 tha) + Edit qualifications (`DVM, E2E-Verified`) + Reload | **PASS** | `doctor_profile`: `6482df32-a148-4da7-b455-0f7f51651280` (`qa.admin.e2e.vet.20261215@careid.test`), `VETERINARY_MEDICINE`, `VERIFIED` |
| **Facilities** | Empty validation + Create (`+16505559905`) + Reload + Edit name (`... Clinic Edited`) + Reload | **PASS** (Fake Verified labels + Edit ZIP empty bug) | `facility`: `6d4e8663-24c6-4e65-b32c-4543811e61a9` (`QA-ADMIN-E2E-20261215 Clinic Edited`), `PENDING` |

> **Data Retention:** Rule ke mutabik synthetic records delete nahi kiye gaye hain. Sabhi upar di gayi IDs test cleanup ke waqt safe tarike se hatai ja sakti hain.

---

## F. Complete Page-by-Page Test Matrix (Round 1 + Round 2)

| Page / Route | Status | Main Observations & Issues |
|---|---|---|
| Login (`/`) | **PASS with Bugs** | `#admin-email` & `#admin-password` dono pre-filled; `Mobile Number & OTP` tab visible; login se pehle 3 `401` API calls; `<title>` login ke baad bhi `Secure Login` rehta hai. |
| Dashboard (`/admin/dashboard`) | **PASS with Bugs** | `Refresh Live Data` HTTP `204` deta hai; `Export Data` download nahi karta balki `/admin/reports/system-health` par le jata hai; High Priority Tasks table clipped. |
| Users (`/admin/users`, `/create`) | **PASS with Bugs** | `PENDING` KPI `0` contradiction; name search `No Users Found` bug; `LAST LOGIN` & Actions clipped; double `<select>` arrow on role dropdown. |
| Patients (`/admin/patients`, `/create`, `/:id`) | **PASS with Bugs** | No horizontal overflow; `Primary Address` shows `"Not provided (Pending Onboarding)"` despite entering address; double `<select>` arrow on Gender. |
| Doctors (`/admin/doctors`, `/create`, `/:id`) | **PASS with Bugs** | `0 DOCTOR role accounts` KPI bug; `Approve Registration` white-on-light-gray low contrast; `License Expiry` / `Office Address` show `—`; table overflow (`1100.6px`). |
| Veterinary Doctors (`/admin/veterinary-doctors`) | **PASS with Overflow** | Sidebar visible; Create & Edit work; table overflow (`1067.16px`), `Account` / `Actions` clipped. |
| Facilities (`/admin/facilities`, `/create`, `/:id`, `/edit`) | **PASS with Bugs** | Sidebar visible; double `<select>` arrows; `PENDING` facility par fake `"Active & Accredited"` / `"Verified Facility"` / `"94% Utilization"`; Edit form me `Postal/ZIP Code` khali load hota hai; table overflow (`1076.6px`). |
| Pet Vault (`/admin/pets`) | **PASS with Minor Bugs** | 3 tabs working (`14` pets, `11` appointments, `35` vaccinations); search bina `Enter` auto-filter nahi karta; `"Dr. Dr. Biswann Prhan"` duplicate prefix; table overflow (`1156px`). |
| Health Records (`/admin/records`, `/medical`, `/dental`, `/vision`, `/upload`) | **PASS with Overflow** | Counts loaded (`142` all: `104` med, `19` dental, `19` vision); severe horizontal overflow on all list tables (`1257px–1860px`); upload button disabled jab form empty ho. |
| OCR Queue (`/admin/ocr/queue`, `/analytics`, `/rejected`, `/verify/:id`) | **PASS with Bugs** | `Pending Reviews: 72`; Verify page par formatted cards ok hain, **lekin** `EXTRACTED CLINICAL VALUES` table multi-word text ko `Value` + `Unit` me tod deti hai (`Dr.` / `Melissa Vance...`); `/rejected` par raw UUID reviewer & duplicate rejection reason; `/analytics` charts empty. |
| Referrals (`/admin/referrals`, `/escalations`, `/audit`) | **PASS with UI Bugs** | Sidebar visible; alternate `Referral Management` top banner wrapping; 3rd tab label inconsistent (`Analytics` vs `Audit History`); `/audit` displays unexposed backend notice (`GET /api/v1/referrals/audit`) aur `"Check Monitoring"` button clipped. |
| Reports (`/admin/reports`) | **FAIL (P0)** | **Browser renderer freeze** (`EVAL_ISOLATED_TIMEOUT`, `InteractiveNodes: 0`). |
| Reports — OCR Performance (`/admin/reports/ocr-performance`) | **PASS with Bugs** | `Rejected Documents: 0` (contradicts `2` in `/ocr/rejected`); `Export` button kuch nahi karta. |
| Reports — System Health (`/admin/reports/system-health`) | **PASS with Label Bug** | Top banner galat `"Referral Management"` likhta hai. |
| Reports — Referral Activity (`/admin/reports/referral-activity`) | **FAIL (P1 Export)** | Top banner galat `"Referral Management"` likhta hai; `Export PDF` click karne par tab block ho jata hai, file download nahi hoti. |
| Consultation Management (`/admin/consultation-management`) | **FAIL (P1 API 500)** | `GET /api/v1/admin/safety-holds/categories?page=1&limit=10` returns **500** (`P2003` FK constraint error). |
| Financing (`/admin/financing`) | **PASS** | `3` applications (`$25,910`), `6` discount requests, filters & layout clean, zero errors. |
| Capacity Monitor (`/admin/operations/capacity`) | **PASS with Data Bug** | Brand-new `QA-ADMIN-E2E-20261215 Clinic Edited` (`0` mapped doctors) par simulated `4 doctors / 25 / 40 (63%)` dikhata hai. |
| Prescription Pickup (`/admin/operations/prescriptions`) | **PASS with Logic Bug** | `READY FOR PICKUP` / `Not Collected` rows simultaneously `Reminder State: Suppressed` dikhati hain. |
| Chat Oversight (`/admin/communication/chat-oversight`) | **PASS** | `27` channels, `84` messages, clean layout; minor missing `<main>` landmark. |
| CMS (`/admin/cms`) | **PASS** | 3 tabs clean load, `1` published page (`Platform Privacy Notice`), zero errors. |
| Legal (`/admin/legal/privacy-policy`, `/terms-conditions`) | **PASS** | Version history & markdown editor working; sidebar galat `CMS Content` highlight karta hai. |
| Settings (all 8 tabs) | **PASS with Bugs** | `Clinical Practice Types` tab sirf `/general` & `/clinical-practice-types` par dikhta hai, baaki 6 tabs par gayab ho jata hai; `/announcements` par tab bar clip & double `<select>` arrow; `/clinical-practice-types` me overflow + test probe rows (`PROBE_409_*`). |
| Audit Dashboard & Log Explorer | **PASS with UI Bugs** | Date range placeholder purana `"Oct 20, 2023 - Oct 27, 2023"`; table overflow (`1186.11px`); missing `<main>` landmark. |
| Security & Compliance / Session Mgmt | **PASS with Minor Overflow** | Active Sessions `30`, 2FA Enforced; slight table overflow & Permission Summary horizontal scrollbar. |
| Notifications (`/admin/notifications`) | **PASS with UI Issue** | `4351` total notifications; pagination `1..200+` crowded buttons. |
| Support (`/admin/support`) | **PASS** | `0` tickets, clean empty state. |
| My Profile (`/admin/profile`) | **PASS with Typos** | Breadcrumb me `"MedVault > Settings > Admin Profile"` typo; `Session Duration` `00:00:00` par stuck; top header user identity alag pages par badalti rehti hai (`Admin User`, `Dr. Evelyn Vance`, `Dr. Robert Chen`, `Super Admin`). |

---

## G. Failed Network Requests Summary (`status >= 400`)

| Method | Endpoint | Status | Context |
|---|---|---|---|
| `GET` | `/api/v1/admin/organizations` | `401` | Login page load (pre-auth) |
| `GET` | `/api/v1/admin/settings?category=BRANDING` | `401` | Login page load (pre-auth) |
| `POST` | `/api/v1/admin/organizations` | `401` | Login page load (pre-auth) |
| `GET` | `/api/v1/admin/safety-holds/categories?page=1&limit=10` | **`500`** | `/admin/consultation-management` (`P2003` FK constraint) |
| `GET` | `/api/v1/auth/me` (+ org/branding) | `401` | Full reload on `/admin/reports/ocr-performance` before token hydration |
| `POST` | `/api/v1/admin/users` | `409` | Phone collision for `+16505559901/9902/9904` (expected duplicate check; resolved with `7901/7902/7904`) |

---

## H. Reverification of All Previously Reported Bugs

| Previous Bug | Fresh Full-Desktop Status |
|---|---|
| Missing sidebar on `/admin/veterinary-doctors`, `/admin/facilities`, `/admin/referrals` | **FALSE POSITIVE** (sidebar visible & usable on all 3) |
| Pre-login `401` API calls (3 calls) | **STILL PRESENT** |
| Pre-filled login credentials | **STILL PRESENT** (`#admin-email` AND `#admin-password` dono pre-filled) |
| Cross-module Patient count mismatch (`692` vs `776`) | **STILL PRESENT** (`692` vs `777` after create) |
| `Users` `PENDING` KPI `0` despite yellow `Pending` badges | **STILL PRESENT** (DB reason confirmed) |
| `Doctors` `0 DOCTOR role accounts` | **STILL PRESENT** (DB me 59 `DOCTOR` role rows hain) |
| Horizontal table overflow on 7+ pages | **STILL PRESENT** (DOM main area `878.4px` wide होने की वजह से) |
| `Clinical Practice Types` tab disappears on other Settings tabs | **STILL PRESENT** |
| Double `<select>` dropdown arrows | **STILL PRESENT** (`Facilities`, `Users/Patients/Doctors Create`, `Announcements`) |
| Stale `<title>` (`Secure Login`) after login | **STILL PRESENT** |
| `MedVault` breadcrumb typo on `My Profile` | **STILL PRESENT** |
| Stale `Oct 2023` date placeholder on Audit Log Explorer | **STILL PRESENT** |
| `GET /api/v1/admin/permissions` returning `0` | **NOT REPRODUCED AS API CALL** (`permissions` DB table is `0`, Roles page uses `ROLE_MATRICES` settings) |
| Patient Profile top/bottom verification badge contradiction | **NOT REPRODUCED** on newly created `QA-ADMIN-E2E-20261215` patient (dono `Pending` consistent dikhe) |

---

## I. Prioritized Bug List (Action Plan for Dev Team)

### P0 — Blocker
1. **Fix `/admin/reports` renderer freeze** (possible infinite re-render / heavy chart / blocking sync loop).

### P1 — High
2. **Fix `GET /api/v1/admin/safety-holds/categories` HTTP `500` (`P2003`)** on Consultation Management.
3. **Fix `Export PDF` tab blocking** on `/admin/reports/referral-activity` and wire working `Export` on `/admin/dashboard` & `/admin/reports/ocr-performance`.
4. **Remove pre-filled `#admin-password` on Login** and gate `/admin/organizations` & `/admin/settings?category=BRANDING` behind auth so pre-login `401` errors stop.
5. **Fix `Facilities` details status mapping:** `PENDING` facility par `"Active & Accredited"`, `"Verified Facility"`, `"HQ Verified"`, aur hardcoded `"94% Utilization"` mat dikhao.
6. **Fix `Capacity Monitor` simulated data** for facilities with `0` mapped doctors.
7. **Fix `Users` directory search by full name** (`QA-ADMIN-E2E-20261215` return `0` kar raha tha).
8. **Fix `OCR Verify` `EXTRACTED CLINICAL VALUES` parser** jo multi-word text ko `Value` + `Unit` me tod raha hai.
9. **Fix `Users` `PENDING` KPI & `Doctors` `DOCTOR role accounts` KPI** queries aur reconcile `692` vs `777` patient counts.

### P2 — Medium
10. **Fix `Facilities Edit` empty `Postal/ZIP Code` prefill** aur `Patients Details` `Primary Address` display bug.
11. **Fix `Prescription Pickup` `Reminder State: Suppressed`** anomaly for `READY FOR PICKUP` rows.
12. **Fix `Referral Management` mislabeled header** on `/reports/system-health` & `/reports/referral-activity` and wrap/alignment on `/referrals`.
13. **Fix `Clinical Practice Types` tab disappearing** on 6 Settings tabs.
14. **Fix responsive table overflow** across `Health Records`, `Referrals`, `Vet Doctors`, `Facilities`, `Doctors`, `OCR Queue`, `Pet Vault`, `Audit Log Explorer`.
15. **Fix `OCR Rejected` duplicate reason text & raw UUID reviewer.**

### P3 — Low / Polish
16. Remove double `<select>` dropdown arrows (CSS `appearance-none`).
17. Update `<title>` dynamically per route (remove stale `Secure Login`).
18. Fix `MedVault` breadcrumb typo on `My Profile`, stuck `Session Duration`, and changing header user name.
19. Update stale `"Oct 20, 2023 - Oct 27, 2023"` placeholder on Audit Log Explorer.
20. Fix duplicate `"Dr. Dr."` prefix on Pet Vault, low-contrast `Approve Registration` button, missing `<main>` landmarks, and crowded Notifications pagination (`1..200+`).

---

## J. Evidence References
- Browser subagent host-verified origin: `http://localhost:5174` (no blocked origins).
- Round 1 final screenshot: `browser_evidence/6f59a990-f8c9-4e23-8bc5-e6c63c18d68a/final_step_71.png`
- Round 2 final screenshot: `browser_evidence/6f59a990-f8c9-4e23-8bc5-e6c63c18d68a/final_step_150.png`
- Report file: `D:\careid\audit_reports\CAREID_ADMIN_WEB_FULL_DESKTOP_E2E_VERIFIED_REPORT.md`

---

## K. Final Verdict
- **Testing Coverage:** **COMPLETE** (Login, Dashboard, all 5 CRUD workflows with DB verification, sidebar reverification, aur saare core + secondary routes test ho chuke hain).
- **Release Decision:** **DO NOT DEPLOY / NOT PRODUCTION-READY** jab tak P0 (`/admin/reports` freeze) aur P1 bugs (`Consultation Management 500`, `Export PDF` block, auth pre-login 401/pre-filled password, fake facility verified labels, KPI/search bugs, OCR value-splitting) fix aur re-verify na ho jayein.
