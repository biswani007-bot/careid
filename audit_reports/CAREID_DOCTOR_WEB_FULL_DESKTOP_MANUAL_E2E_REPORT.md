# CareID Doctor Web — Full-Desktop Manual E2E Report

**Date:** 15 December 2026  
**Actual Doctor Web URL:** `http://localhost:5173` (`careid-integration-doctor-web`)  
**Backend API:** `http://127.0.0.1:3001/api/v1` (`careid-integration-backend`)  
**Browser Viewport:** `1920 × 1080` (`bodyBox: 1920×1080`, zero horizontal overflow on tested desktop pages)  
**Test Mode:** TESTING-ONLY (Koi source code edit, bug fix, DB reset, ya real record deletion nahi kiya gaya)  
**Synthetic Test Marker:** `QA-DOCWEB-E2E-20261215`  

> **Security Note:** Is report me koi password, OTP code, ya JWT token print/store nahi kiya gaya hai.

---

## A. Overall Testing Summary

- **Routes Discovered (`src/routes/index.tsx`):** `70+` routes across Auth, Human Workspace, Veterinary Workspace, aur Shared Utility modules.
- **Unique Screens/Workflows Executed:** **54** rows tracked in [CAREID_DOCTOR_WEB_E2E_COVERAGE_MATRIX.md](file:///D:/careid/audit_reports/CAREID_DOCTOR_WEB_E2E_COVERAGE_MATRIX.md).
- **Result Breakdown:**
  - **PASS (incl. minor UI/data notes):** `41`
  - **FAIL:** `11`
  - **BLOCKED:** `1` (Physical camera scanner — headless browser me camera hardware nahi hota)
  - **NOT TESTED:** `1` (`/auth/reset-password` — live email reset token required)
- **Overall Testing Status:** **COMPLETE — ALL ACCESSIBLE WORKFLOWS TESTED** (Human Doctor `+16505550003` AND Veterinary Doctor `+918114794703` dono full-desktop `1920×1080` par manually test kiye gaye).
- **Production Readiness:** **NOT READY** (P0 clinical isolation leak + kai P1 functional/data/raw-JSON bugs confirmed hain).

---

## B. Module-Wise Results (Simple Hinglish)

- **Authentication & Security Guards (`PASS` with 1 bug):** Login/Logout, invalid OTP, session persistence on reload, browser back after logout, aur **both-way cross-workspace isolation** (`HUMAN ↔ VETERINARY`) 100% securely kaam karte hain. Sirf `/auth/register` par pre-filled Account Password input mila.
- **Dashboard (`FAIL`):** KPIs load hote hain (`Today's Appointments: 0`, `Pending Lab Reviews: 80`, `Critical Alerts: 4`, `Avg. Consult Time: 0 min`) aur sidebar sticky hai (`256px`). Lekin load hote hi **40+ `403 Forbidden` API calls** fire hoti hain, `Review` button `403` error deta hai, aur Recent Labs me raw OCR text + veterinary records dikhte hain.
- **Patient Directory & Isolation (`PASS` with bugs):** `33` patients, search/pagination/gender filter kaam karte hain, aur Patient A vs Patient B switch karne par **koi cross-patient data leak nahi hua**. Minor bugs: `Active` pill filter nahi karta, `/patients/:id/financing` me `404` + missing header + wrong math.
- **Medical Records & Prescriptions (`FAIL`):** Clinical Note creation & Electronic Prescription submission (`POST 201 Created`) dono DB me save hue aur reload ke baad wapas aaye. Lekin `/records/prescriptions` par **massive raw JSON leak** hai, **no search/filter controls**, `/records/imaging` preview **`403 Failed to stream attachment`**, aur veterinary records human patient ke records me dikh rahe hain.
- **Referrals (`FAIL`):** Referral list, detail, CSV export, aur new referral submission (`REF-2026-00019`) DB me save hue. Lekin **self-referral bug** confirm hua (`referring_doctor_id === receiving_doctor_id`), aur `More Filters` sirf toast banner dikhata hai.
- **Reports (`FAIL`):** `/reports/exports` ke CSV & JSON downloads sahi chale. Lekin `/reports` par `Export CSV` click karne se `.pdf` file download hui, `Today's Reports` 7 din ka total (`85`) dikhata hai, `/reports/critical` bina ID fail hota hai, aur `/reports/outcomes` UI me **Raw Backend Analytics JSON** dump karta hai.
- **Treatment Offers & Appointments (`FAIL`):** Offers list load hui (`93`), par `/appointments` route `404` deta hai, `/treatment-offers/:id/status` & `/accepted` **`"Patient Record ()"` aur `$0.00`** dikhate hain, aur `CANCELLED` offer `Active/Accepted` tab me aa rahi hai.
- **Shared Utility Routes (`PASS` except Support):** Notifications (`Mark as read` `204`), Profile, Security, Notification Prefs, Schedule, EHR, aur Chat Console sahi chale. **Support** page par `Submit IT Support Ticket` button **dead** hai.
- **Veterinary Doctor Workspace (`PASS` — Very Clean!):** `+918114794703` (`Dr. Biswann Prhan`) login karne par `/veterinary/dashboard`, `/pets` (`3` pets), `/appointments` (`5`), `/owners` (`2` unique grouped guardians), aur `/prescriptions` sab **0 errors, 0 failed API calls, 0 raw JSON, 0 human data leak** ke saath chale!

---

## C. Confirmed P0 Bugs (Critical)

1. **Human vs Veterinary Clinical Record Mixing (Data Isolation Issue):**
   - **Where:** `/dashboard` (Recent Labs), `/records` (human patient `PhaseThreeA Synthetic54928981`), `/referrals/new`, `/reports`.
   - **Actual:** Veterinary hospital records (`Northside Veterinary Hospital`, `SUMMIT VETERINARY HOSPITAL`) ek **Human MD** aur **Human Patient** ke clinical views me dikh rahe hain.
   - *(Note: Route-level workspace guard `RoleRouteGuard` sahi kaam karta hai — `HUMAN` vet routes nahi khol sakta aur `VET` human routes nahi khol sakta.)*

---

## D. Confirmed P1 Bugs (High Priority)

1. **Massive Raw JSON Leak on `/records/prescriptions` (`Clinical Timeline & Notes`):**
   - Raw JSON objects (`medication_1: {"name":"Subcutaneous Fluids",...}`, `lab_1: {...}`) aur `Extracted Fields:` key-value dumps directly clinical UI me dikh rahe hain.
2. **Raw Backend Analytics JSON on `/reports/outcomes`:**
   - UI directly `"Raw Backend Analytics Response"` (`{"module":"patient","total":0,...}`) render karta hai aur metrics `0` / `—` hain.
3. **Self-Referral Bug (`/referrals/new` → PostgreSQL Confirmed):**
   - `REF-2026-00019` (`5b96b772-6a82-47d5-9d92-f4c3c0496c28`) me **referring_doctor_id** aur **receiving_doctor_id** dono identical (`771bee09-3092-4599-9e76-fc31f97f7d05`) save ho gaye.
4. **40+ Bulk `403 Forbidden` Requests on `/dashboard` Load + `Review` Button `403`:**
   - Dashboard load hote hi 40+ unlinked patient `medical-records` calls `403` fail hoti hain; `Review` button click karne par `403 ("You can only update clinical records that you authored")`.
5. **Broken Imaging Preview (`/records/imaging`):**
   - Preview panel me **`HTTP 403: Failed to stream attachment`** error.
6. **Broken Offer Detail Data Binding (`/treatment-offers/:id/status` & `/accepted`):**
   - `TO-2026-00022` par **`"Patient Record ()"`**, blank demographics, aur **`$0.00`** (real amount `USD 910` ki jagah).
7. **Broken `/reports` `Export CSV`:**
   - `Export CSV` button `.pdf` file (`careid-clinical-record.pdf`) download karta hai aur PDF toast dikhata hai.
8. **Pre-filled Account Password on `/auth/register`:**
   - Registration page load par password field already pre-filled (`passwordHasValue: true`).
9. **`/patients/:id/financing` Broken:**
   - Missing top header, `404` on `/treatment-offers/.../financing`, false `No known allergies`, aur broken amortization math (`$368.33/mo * 12` on `$1,000`).

---

## E. Confirmed P2 Bugs (Medium Priority)

1. **`/records/prescriptions`:** Search aur Filter controls bilkul missing hain.
2. **`/records/prescriptions/new`:** Bina manual `Screen Interactions` click ke submit fail hota hai (even though `check-interactions` `200 OK` deta hai); `201 Created` ke baad redirect nahi hota.
3. **`/records/notes/new`:** SOAP Note ka Treatment Plan text `/records` ke `Current Medications` widget me leak hota hai.
4. **`/records/labs`:** Prescription (`METRO HEALTH MEDICAL CLINIC Prescription`) `Lab Report` category me stored hai; Age (`1975-04-30`) aur DOB (`50`) swapped; BP truncated (`140/ mmHg`).
5. **`/appointments`:** Direct route **`HTTP 404 • ROUTE UNRECOGNIZED`** deta hai.
6. **`/support`:** `Submit IT Support Ticket` button completely **dead** hai.
7. **`/referrals`:** `More Filters` button modal kholne ki jagah sirf toast banner dikhata hai.
8. **`/facilities` & `/referrals/new`:** `8x` duplicate `CareID Central Medical Center (Lahore)` aur `2x` duplicate `Testing Hospital (Bhubaneswar)` entries (`0 Active`).
9. **`/reports/critical`:** Bina ID navigate karne par error page (`Diagnostic Report Not Found`).
10. **`/treatment-offers`:** `CANCELLED` offer (`TO-2026-00024`) `Active/Accepted` lists me appear hoti hai.
11. **`/patients`:** `Active` status filter pill list ko filter nahi karta.
12. **`/notifications`:** Ek baar transient `401` on `GET /api/v1/notifications/unread-count`.

---

## F. Confirmed P3 Bugs (Low / Polish)

- Raw enums in UI: `O_POSITIVE`, `B_POSITIVE`, `OTHER`/`MALE`, `FULL_PAYMENT`.
- Duplicate units/text: `mmHgmmHg` on BP, duplicate phone number in Patient ID badge (`#+16505557863`).
- Wrong breadcrumbs: `/patients/new` (`Patient Profile`), `/records/prescriptions/new` (`Register Patient`), `/cash-discount-requests` (`Cash-discount-requests`).
- `/settings/ehr`: Status badges background decorative circles se partially clip ho rahe hain.
- `/veterinary/pets`: Search typing par filter nahi karta (`Enter` dabana padta hai); sidebar `Medical Records` (`?tab=vault`) koi tab highlight nahi karta; fixture `test` encounter me `Temp: 96 °C`.
- `/veterinary/appointments`: No status tabs/filters ya count badge.
- `/records`: Nested `<main>` landmarks.

---

## G. Clinical Workflow Verification (UI → API → PostgreSQL → Reload)

| Workflow | Status | Verified DB Record / Result |
|---|---|---|
| Patient Identity Isolation (`A` vs `B`) | **PASS** | Zero cross-patient leakage on Profile, `/records`, `/history`, `/vitals` |
| Clinical SOAP Note Creation | **PASS** | `medical_records`: `b8459b5d-bfbc-4648-9732-7bd019eb1d0d` (`FINAL`, persisted) |
| Electronic Prescription Submission | **PASS** | `prescriptions`: `01cf173f-0954-403a-abf9-75f051c34979` (`ACTIVE`, doctor `771bee09-...`, persisted) |
| Referral Creation | **FAIL (self-referral)** | `patient_referrals`: `5b96b772-6a82-47d5-9d92-f4c3c0496c28` (`REF-2026-00019`, `referring === receiving`) |
| Cross-Workspace Consent/Role Guard | **PASS (SECURE)** | `HUMAN → /veterinary/*` & `VET → /dashboard,/patients,/treatment-offers` dono `403` blocked |
| Logout & Browser Back | **PASS (SECURE)** | Dono workspaces me Back `/auth/login` par hi raha |
| Veterinary Pet Chart & Owners | **PASS** | Zero human data, 2 unique guardians, 3 pets, 5 appointments |

---

## H. Blocked & Not-Tested Workflows

1. **Physical Camera Scanner (`/records/upload`):** `BLOCKED` — headless browser environment me camera hardware available nahi hai.
2. **Reset Password (`/auth/reset-password`):** `NOT TESTED` — live email reset token flow trigger nahi kiya gaya.

---

## I. Evidence
- Coverage Matrix: [CAREID_DOCTOR_WEB_E2E_COVERAGE_MATRIX.md](file:///D:/careid/audit_reports/CAREID_DOCTOR_WEB_E2E_COVERAGE_MATRIX.md)
- Evidence Folder: `D:\careid\audit_reports\doctor_web_full_desktop_e2e_evidence`
- Host-verified browser origin: `http://localhost:5173` (no blocked origins)
- Round 1 final screenshot: `browser_evidence/ddaba385-4c46-450b-983e-9040342b6377/final_step_89.png`

---

## J. Final Verdict

- **Testing Completeness:** **COMPLETE — ALL ACCESSIBLE WORKFLOWS TESTED** (Human + Veterinary dono workspaces `1920×1080` par verify hue; sirf physical camera scanner `BLOCKED` aur password-reset link `NOT TESTED`).
- **Production Readiness:** **NOT PRODUCTION-READY** — P0 veterinary-in-human record mixing aur P1 bugs (raw JSON leaks, self-referral, 40+ `403` dashboard fan-out, imaging `403`, offer `$0.00` binding, `Export CSV` returning PDF, pre-filled register password) fix aur re-verify karne honge.
