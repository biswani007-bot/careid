# CareID Admin Web — Complete Manual E2E Testing Report

**Date:** 2026-12-15  
**URL Tested:** `http://localhost:5174` (`careid-integration-admin-web`, HTTP `200 OK`)  
**Backend API:** `http://127.0.0.1:3001/api/v1` (`careid-integration-backend`, healthy)  
**Test Account:** Authorized local `SUPER_ADMIN` (`superadmin@careid.test` — password NOT logged/stored)  
**Mode:** TESTING-ONLY (koi source code edit, bug fix, DB reset, ya production change nahi)

---

## A. Overall Testing Summary

- **Total Admin Web routes discovered in `App.tsx`:** ~110 route entries (including redirect aliases) covering **22+ unique modules/pages**.
- **Pages / Modules manually visited in real browser:** **18** (`Login` + empty/invalid validation + responsive, `Dashboard`, `Users` + 3-dot menu, `Patients` + `Patient Profile`, `Doctors`, `Veterinary Doctors`, `Facilities`, `Pets`, `Health Records`, `OCR Queue`, `Referrals`, `Reports`, `Audit Log Explorer`, `Settings` — General, Roles, Security, Practice Types, `Consultation Management`, `Notifications`, `Support`, `My Profile`, `Logout` + Back-button).
- **Total checks evaluated:** 40
  - **PASS:** 24
  - **FAIL (confirmed bugs):** 12
  - **BLOCKED:** 0
  - **NOT TESTED (write/destructive/secondary sub-pages):** 4 (User/Doctor/Patient Create forms submit, Doctor Approval/Rejection write, CMS / Legal / Financing / Capacity / Prescription Pickup / Chat Oversight pages)
- **Console errors during authenticated walkthrough:** **0**
- **Failed network requests during authenticated walkthrough:** **0** (3 `401` calls occurred on unauthenticated Login load — see Bug #4)
- **Overall condition:** Admin Web stable hai, authentication/protected-route redirects/logout sahi chal rahe hain, aur **`Users` 3-dot menu mein `Verify Account` / `Verified` properly dikh raha hai**. Lekin **cross-module count mismatches, missing sidebar navigation on 3 pages, login pre-filled test email/OTP tab, aur table overflow bugs** abhi fix hone baaki hain.

---

## B. Critical Bugs — P0

Koi confirmed **auth bypass** ya **cross-account data exposure** nahi mila.
- Unauthenticated `/admin/users` API → **HTTP `401`**
- Wrong password → **HTTP `401`**
- Direct `/admin/dashboard` & `/admin/users` navigation without login → redirected to `/`
- Logout + browser Back button → login form par hi raha (no cached private dashboard)

---

## C. High-Priority Bugs — P1

1. **Cross-module count mismatch (`Patients`, `Doctors`, `Users PENDING`):**
   - `Dashboard` & `Reports`: `692` patients vs `Patients Directory`: **`776` patients** (772 Pending, 4 Verified).
   - `Users Directory`: **`PENDING` KPI = `0`**, jabki kai rows par yellow `Pending` verification badge dikh raha hai.
   - `Doctors Directory`: `81` total doctors (`0 DOCTOR role accounts`!) vs `Reports`: `50` registered doctors vs `Dashboard`: `10` verified doctors.
2. **Pre-filled Super Admin Email & Unsupported OTP Tab on Public Login:**
   - `#admin-email` pre-filled with `superadmin@careid.test` (`#admin-password` empty hai).
   - `Mobile Number & OTP` tab pre-filled with `+16505550001` (`for test superadmin`), jabki backend `ADMIN`/`SUPER_ADMIN` ko OTP login se block karta hai.
3. **Missing Sidebar Navigation on 3 Pages (Navigation Trap):**
   - `/admin/veterinary-doctors`, `/admin/facilities`, aur `/admin/referrals` alternate header render karte hain **bina sidebar aur bina hamburger menu ke** — doosre admin sections par wapas jaana mushkil hota hai.

---

## D. Medium-Priority Bugs — P2

4. **3 Unauthenticated `401` API Calls on Login Page Load:**
   - `http://localhost:5174/` khulte hi `GET /admin/organizations`, `GET /admin/settings?category=BRANDING`, aur **`POST /admin/organizations`** fire hoti hain — teeno `401 Unauthorized` return karti hain.
5. **Contradictory Verification Status on Patient Profile:**
   - Top badge kehta hai **`Active Verified`**, jabki neeche `Account Details` mein **`Verification Level: Tier 1 (Pending Verification)`** likha hai.
6. **Horizontal Table Overflow at ~963px Default Width:**
   - `Health Records` (`1860px`), `Referrals` (`1225px` — clips `Date`/`Status`/`Actions`), `Pets` (`1156px`), `Doctors` (`1101px`), `OCR Queue` (`1083px`), `Veterinary Doctors` (`1067px` — clips `Actions`), `Facilities` (clips `Status`).
7. **Settings Sub-Navigation Inconsistency & Overlap:**
   - `Clinical Practice Types` tab `Roles` & `Security` routes par gayab ho jaata hai (sirf `General` par dikhta hai).
   - `Security` breadcrumb top search bar se slightly collide karta hai, aur `OCR & Notifications` tab right side par clip hota hai.
8. **Referrals Top-Bar Avatar Wrap Bug:**
   - ~963px par profile avatar `Search...` input ke neeche doosri line par wrap ho jaata hai.
9. **Empty Permissions Catalogue:**
   - `GET /api/v1/admin/permissions` returns `0` items; `Settings -> Security` shows `0 policies active`.

---

## E. Minor Bugs — P3

10. **Low-contrast Login Error Banner:** Pale pink/gray text on pale pink background (`Invalid email or password...`).
11. **Stale Branding / Page Title / Placeholder Text:**
    - Browser `<title>` har authenticated page par `"CareID Admin Portal — Secure Login"` hi rehta hai.
    - `My Profile` breadcrumb **`MedVault > Settings > Admin Profile`** dikhata hai (`CareID` nahi).
    - `Audit Log Explorer` date range placeholder **`Oct 20, 2023 - Oct 27, 2023`** dikhata hai (jabki Dec 2026 ke logs aa rahe hain).
    - `Facilities` dropdowns (`All Statuses`, `All Types`) mein double arrow dikhta hai.
    - Dashboard System Logs mein raw labels (`ME PROFILE VIEW`, `SESSIONS VIEW`).
    - Sidebar bottom items chhoti viewport height par sticky footer ke peeche clip hote hain.

---

## F. Module-Wise Results

| Module / Route | Result | Key Observation |
|---|---|---|
| Login (`/`) | **FAIL (P1/P2/P3)** | Validation & redirects PASS; pre-filled email/OTP tab, 3 `401` calls, low-contrast banner |
| Dashboard (`/admin/dashboard`) | **PASS (minor UI)** | 0 errors; KPI mismatch vs Directories; `PENDING REFER...` truncation |
| Users (`/admin/users`) | **PASS (KPI mismatch)** | Search, pagination, `Verified`/`Pending` badges, 3-dot `Verify Account` / `Verified` menu work |
| Patients (`/admin/patients` + detail) | **PASS (UI contradiction)** | Search & profile work; `Active Verified` vs `Pending Verification` contradiction |
| Doctors (`/admin/doctors`) | **PASS (overflow)** | `81` total, `0 DOCTOR role accounts` note; `1101px` table overflow |
| Veterinary Doctors (`/admin/veterinary-doctors`) | **FAIL (nav + overflow)** | No sidebar/menu; `Actions` column clipped at ~963px |
| Facilities (`/admin/facilities`) | **FAIL (nav + overflow)** | No sidebar/menu; `Status` clipped; double select arrows |
| Pet Vault (`/admin/pets`) | **PASS (overflow)** | `14` pets, `35` vaccines; `1156px` table overflow |
| Health Records (`/admin/records`) | **PASS (heavy overflow)** | `142` records (`104` Medical, `19` Dental, `19` Vision); `1860px` wide table |
| OCR Queue (`/admin/ocr/queue`) | **PASS (overflow)** | `72` pending reviews; `1083px` table overflow |
| Referrals (`/admin/referrals`) | **FAIL (nav + wrap + overflow)** | No sidebar; avatar wraps; `Date`/`Status`/`Actions` clipped |
| Reports (`/admin/reports`) | **PASS** | Clean layout, 0 errors |
| Audit Log Explorer (`/admin/audit-log-explorer`) | **PASS (stale label)** | Live Dec 2026 logs; stale 2023 date placeholder |
| Settings (General / Roles / Security / Practice Types) | **PASS (sub-nav bugs)** | Tab disappears on Roles/Security; slight overlap; `PROBE_*` test rows |
| Consultation Management | **PASS** | Procedure catalogue & tabs load cleanly |
| Notifications (`/admin/notifications`) | **PASS** | `4351` total, `0` unread, `19` system alerts |
| Support (`/admin/support`) | **PASS** | Clean empty state (`0` tickets) |
| My Profile (`/admin/profile`) | **PASS (MedVault typo)** | Breadcrumb still says `MedVault` |
| Responsive (`1440px`, `1280px`, `393px`) | **PASS (Users scrolls on 393px)** | Dashboard fits cleanly on all 3 widths; Users scrolls horizontally on `393px` |
| Logout & Back-button | **PASS** | Redirects to `/` and hides private data |

---

## G. Blocked and Not-Tested Features

- **NOT TESTED (read-only safety / time scope):**
  - Creating/editing users, doctors, patients, or facilities via submit forms.
  - Doctor approval/rejection write mutation on a pending synthetic doctor.
  - Secondary routes: `/admin/cms`, `/admin/financing`, `/admin/operations/capacity`, `/admin/operations/prescriptions`, `/admin/communication/chat-oversight`, `/admin/legal/*`.

---

## H. Evidence
- Authenticated browser walkthrough executed by `Admin Web Login Verifier` subagent against `http://localhost:5174` (latest host-verified screenshot: `final_step_73.png`).
- Read-only backend API verification script (`verify_admin_apis.py`): `401` unauthenticated/bad password, `200` on core Admin APIs.

---

## I. Final Verdict

- **Coverage Status:** **INCOMPLETE — SOME ACCESSIBLE WORKFLOWS NOT TESTED** (all 18 core sidebar modules & login/logout manually verified in browser; secondary CR/legal/CMS routes and write/approval submissions not executed).
- **Production Readiness:** **Nahi (Not Production Ready)** — pehle P1 cross-module count mismatches, missing sidebar on 3 pages (`Veterinary Doctors`, `Facilities`, `Referrals`), login pre-filled test email/OTP tab, aur login-load `401` calls fix hone chahiye.
