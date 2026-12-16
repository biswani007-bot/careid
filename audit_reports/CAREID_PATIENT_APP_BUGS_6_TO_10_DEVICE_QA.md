# CareID Patient App — Bugs #6–10 & Additional UI Fixes Device QA Report

**Date:** 2026-12-16  
**Target App:** `D:\careid\CAREID_patient_app` (`applicationId`: `com.example.care_id_doctor_app`)  
**Device Model / OS:** `A001T` (`GalaxianIND`), Android 16 (API 36), `android-arm64`  
**Device ID:** `0025565BN000479`  
**Local Backend:** `http://127.0.0.1:3001/api/v1` (`careid-integration-backend` Up/healthy, `HTTP 200` on `/api/v1/health`, forwarded via `adb -s 0025565BN000479 reverse tcp:3001 tcp:3001`)  

---

## Summary Matrix

| Item | Description | Status |
|---|---|---|
| **Bug #6** | Active Sessions information mismatch (`2 active on Mobile & Web` vs `No active sessions found.`) | **PASS** |
| **Bug #7** | Incorrect security & biometric information (`Vault Protection: High`, `Face ID`, `Fingerprint: Set`, `Last changed 3 months ago`) | **PASS** |
| **Bug #8** | Terms & Privacy Policy opens onboarding consent flow | **PASS** |
| **Bug #9** | Support Center redirects to Doctor Messages / Live Chat | **PASS** |
| **Bug #10** | Consent Management opens Security & Privacy instead of dedicated consent interface | **PASS** |
| **Fix A** | Hardcoded stock profile photos in Insurance ID & Add Family Member headers | **PASS** |
| **Fix B** | Add Family Member header truncation (`Add Family Me...`) | **PASS** |
| **Fix C** | Home Screen `Health Records` heading clipping behind top app bar | **PASS** |

---

## 1. Root Cause & Before/After Behavior

### Bug #6 — Active Sessions Information Mismatch
- **Root Cause:**
  1. `ProfileSettingsHubPage` hardcoded `subtitle: '2 active on Mobile & Web'` instead of querying `AuthService.instance.getActiveSessions()`.
  2. `AuthService.getActiveSessions()` checked `if (response.isSuccess && response.data is List)`, whereas NestJS wraps `GET /api/v1/auth/sessions` in `{ success: true, data: [...] }`, causing `SecurityPrivacyControlsPage` to fail parsing and display `'No active sessions found.'`.
- **Before:** Profile Hub showed `2 active on Mobile & Web`; Security & Privacy showed `No active sessions found.`.
- **After:** Both screens use `AuthService.instance.getActiveSessions()` (with `{ data: [...] }` unwrapping and unavailable/empty distinction). On device (`after_bug6_profile_hub.png` & `after_bug6_bug7_security.png`), Profile Hub displays `42 active sessions` and Security & Privacy renders the live active session list (`Mobile Device`, `Current`, `Revoke`, `Revoke All Others`), refreshing on return.

### Bug #7 — Incorrect Security and Biometric Information
- **Root Cause:** `SecurityPrivacyControlsPage` and `ProfileSettingsHubPage` contained hardcoded/iOS-specific strings (`'Vault Protection: High'`, `'Face ID'`, `'Use FaceID or Fingerprint'`, `'Set'` badge on Fingerprint, and `'Last changed 3 months ago'` on Change PIN).
- **Before:** Displayed fabricated security/biometric claims on Android (`before_bug6_profile_hub.png`, `before_bug6_bug7_security.png`).
- **After (`after_bug6_profile_hub.png`, `after_bug6_bug7_security.png`):**
  - `Vault Protection` shows neutral verified copy without `: High`.
  - Android shows `Biometric Unlock` (`Use device biometrics when supported`) and `Use device biometrics` on Profile Hub instead of `Face ID` / `FaceID`.
  - `Fingerprint` removes the fabricated `Set` badge and states `Managed by your device security settings`.
  - `Change PIN` displays `Last changed: Not available`.

### Bug #8 — Terms & Privacy Policy Navigation
- **Root Cause:** `ProfileSettingsHubPage` routed `terms_privacy` to `AppRoutes.privacyConsents` (onboarding consent).
- **Before:** Tapping `Terms & Privacy Policy` reopened onboarding consent.
- **After (`after_bug8_terms_privacy.png`):** Created `TermsPrivacyPolicyPage` (`AppRoutes.termsPrivacyPolicy`) backed by `GET /api/v1/cms/policies`, rendering published policies (`CareID Master Terms of Service v3.1`, `HIPAA & Patient Data Privacy Policy v2.4`) with back navigation.

### Bug #9 — Support Center Navigation
- **Root Cause:** `ProfileSettingsHubPage` routed `support_center` to `AppRoutes.liveChat` (Doctor Messages).
- **Before:** Tapping `Support Center` redirected patients into Doctor Messages.
- **After (`after_bug9_support_center.png`):** Created `SupportCenterPage` (`AppRoutes.supportCenter`) backed by `GET /api/v1/support/tickets` and `POST /api/v1/support/tickets`, displaying the patient's support tickets (`No Support Tickets Yet` + `+ New Ticket`) separate from Doctor Messages.

### Bug #10 — Consent Management Navigation
- **Root Cause:** `ProfileSettingsHubPage` routed `consent_management` to `AppRoutes.profileSecurityPrivacy` instead of `AppRoutes.manageSharedAccess`.
- **Before:** Tapping `Consent Management` opened Security & Privacy.
- **After (`after_bug10_consent_management.png`):** Routes directly to `AppRoutes.manageSharedAccess` (`Manage Access / Secure Sharing Hub`), displaying active doctor sharing consents and `Revoke Access` / `+ Add Doctor`.

### Additional Fix A — Hardcoded Profile Photos (Insurance ID & Add Family Member)
- **Root Cause:** `InsuranceDashboardPage` used `Image.asset(InsuranceAssets.avatarUser)` and `AddFamilyMemberFormPage` / `AddFamilyMemberAccessPage` / `AddFamilyMemberReviewPage` used `AssetImage('assets/images/patient_avatar.png')`.
- **Before (`before_fixA_insurance.png`, `before_fixAB_add_family.png`):** Both headers displayed unrelated stock photographs.
- **After (`after_fixA_insurance.png`, `after_fixAB_add_family.png`):** Both headers render `ListenableBuilder(listenable: DemoPatientProfileStore.instance, ...)` + `CareIDAvatarImage` showing the authenticated account holder's avatar.

### Additional Fix B — Add Family Member Header Truncation
- **Root Cause:** Header used `Flexible` + `Spacer()` with `fontSize: 20` and `horizontal: 16` padding, causing `'Add Family Member'` to truncate to `'Add Family Me...'`.
- **After (`after_fixAB_add_family.png`):** Adjusted header padding/spacing and wrapped title + CareID badge in `Expanded` at `fontSize: 18` across Form, Access, and Review pages; full `'Add Family Member'` title renders cleanly.

### Additional Fix C — Home Screen Heading Clipping
- **Root Cause:** `HomePage` placed `_buildTopAppBar()` inside a `Stack` over `SingleChildScrollView` (`padding: EdgeInsets.only(top: 68, ...)`), allowing scrolled headings (`Health Records`) to clip behind the translucent top bar.
- **After (`after_fixC_home_scroll.png`):** Placed `_buildTopAppBar()` above `Expanded(child: SingleChildScrollView(...))` in a `Column` so scrolled content is bounded cleanly below the app bar.

---

## 2. Modified & Created Files
- `D:\careid\CAREID_patient_app\lib\features\auth\data\auth_service.dart`
- `D:\careid\CAREID_patient_app\lib\features\profile\presentation\pages\profile_settings_hub_page.dart`
- `D:\careid\CAREID_patient_app\lib\features\profile\presentation\pages\security_privacy_controls_page.dart`
- `D:\careid\CAREID_patient_app\lib\features\profile\presentation\pages\terms_privacy_policy_page.dart` (new)
- `D:\careid\CAREID_patient_app\lib\features\profile\presentation\pages\support_center_page.dart` (new)
- `D:\careid\CAREID_patient_app\lib\core\routing\app_routes.dart`
- `D:\careid\CAREID_patient_app\lib\features\family\presentation\pages\add_family_member_form_page.dart`
- `D:\careid\CAREID_patient_app\lib\features\family\presentation\pages\add_family_member_access_page.dart`
- `D:\careid\CAREID_patient_app\lib\features\family\presentation\pages\add_family_member_review_page.dart`
- `D:\careid\CAREID_patient_app\lib\features\insurance\presentation\pages\insurance_dashboard_page.dart`
- `D:\careid\CAREID_patient_app\lib\features\home\presentation\pages\home_page.dart`
- `D:\careid\CAREID_patient_app\test\bugs_6_to_10_regression_test.dart` (new)

## 3. Backend Changes
- None required (`GET /api/v1/auth/sessions`, `GET /api/v1/cms/policies`, `GET /api/v1/support/tickets`, `POST /api/v1/support/tickets`, and `/api/v1/security/consents` already existed).

---

## 4. Validation, Build & Device Verification
- **`flutter analyze`:** `0` errors across all modified/new files (only pre-existing infos/warnings).
- **`flutter test test/bugs_6_to_10_regression_test.dart test/patient_p1_fixes_test.dart test/family_member_photo_test.dart`:** **17/17 PASSED** (`All tests passed!`) after the final edit.
- **`flutter build apk --debug --dart-define=USE_LOCAL_BACKEND=true`:** **SUCCEEDED**.
- **`adb -s 0025565BN000479 install -r`:** **Success** (`com.example.care_id_doctor_app` launched with session preserved).

## 5. Screenshots (`D:\careid\audit_reports\evidence\patient_app_bugs_6_to_10\`)
- `before_bug6_profile_hub.png` → `after_bug6_profile_hub.png`
- `before_bug6_bug7_security.png` / `before_bug6_sessions_empty.png` → `after_bug6_bug7_security.png`
- `after_bug8_terms_privacy.png`
- `after_bug9_support_center.png`
- `after_bug10_consent_management.png`
- `before_fixA_insurance.png` → `after_fixA_insurance.png`
- `before_fixAB_add_family.png` → `after_fixAB_add_family.png`
- `before_fixC_home_scroll.png` → `after_fixC_home_scroll.png`

## 6. Remaining Blockers
- None for Bugs #6–10 or Additional Fixes A–C.
