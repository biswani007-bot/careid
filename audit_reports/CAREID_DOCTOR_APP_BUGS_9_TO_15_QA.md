# CareID Doctor App — Bugs #9–15 Fix & End-to-End QA Report

**Date:** 2026-12-17  
**Environment:** Local Integration (`http://127.0.0.1:3001/api/v1`)  
**Physical Android Device:** `0025565BN000479` (`A001T`)  
**Doctor App Package:** `com.careid.doctor` (Patient App `com.example.care_id_doctor_app` preserved)  
**Test Account:** Dr. Sarah Jenkins, MD (`+16505550003`)  
**Evidence Directory:** `D:\careid\audit_reports\evidence\doctor_app_bugs_9_to_15\`

---

## Executive Summary

All seven Doctor App bug groups (**#9 through #15**) were investigated, fixed, covered by automated regression tests, built into `app-debug.apk` (`USE_LOCAL_BACKEND=true`), and verified end-to-end on physical Android device `0025565BN000479`.

| Bug | Summary | Status | Evidence |
|---|---|---|---|
| **#9** | Account Settings shows `Cardiology` AND `Specialty: Not specified` | **PASS** | `06_account_settings.png` |
| **#10** | Hardcoded `Health Vault 360 Doctor App v3.4.1 (Build 892)` | **PASS** | `05_profile_version.png`, `10_help_support.png` |
| **#11** | All notifications grouped under `Today` + `unread messages` wording + raw `LEGAL_CONSENT` | **PASS** | `03_notifications.png`, unit tests |
| **#12** | Initials `DM` instead of `SJ` + 6 screens referencing `doctor_vance_avatar.png` + `DR` fallback | **PASS** | `01_initial.png`, `03_notifications.png`, `04_profile.png`, `08_professional_credentials.png`, `09_security_privacy.png`, `10_help_support.png` |
| **#13** | Dashboard bottom clearance vs Scan QR button, `Live\nQueue` / `View\nAll` breaks, hardcoded `—` profile stats | **PASS** | `02_dashboard_scrolled.png`, `04_profile.png` |
| **#14** | `Use Face ID or Fingerprint` on Android, US-only credential labels, `LEGAL_CONSENT`, `CAREiD` casing | **PASS** | `09_security_privacy.png`, widget/unit tests |
| **#15** | Create Referral hardcoded `'Tap to re-select Dr. Sarah Jenkins, MD'` & self-referral selection | **PASS** | `16_create_referral.png`, `17_search_self.png`, `18_search_other_doctor.png`, `20_referral_sent.png`, `21_referrals_updated.png` |

---

## Detailed Root Causes & Fixes

### Bug #9 — Account Settings Specialty Consistency
- **Root Cause:** `DoctorSettingsHubScreen` (`lib/features/profile_settings/doctor_settings_hub_screen.dart`) used `_liveSpecialty` in the header subtitle but fell back to `widget.specialty ?? args?['specialty'] ?? 'Not specified'` for the `Specialty` field.
- **Fix:** Updated `specialty` in `DoctorSettingsHubScreen` to prefer `_liveSpecialty` first.
- **Verification:** On device (`06_account_settings.png`), both header subtitle and `Specialty` field display `Cardiology`.

### Bug #10 — Dynamic Application Version Metadata
- **Root Cause:** `DoctorProfileScreen` and `SupportAppInfoScreen` hardcoded `'Health Vault 360 Doctor App v3.4.1 (Build 892)'` and `'3.4.1 (Build 892)'`.
- **Fix:** Added native Android `MethodChannel('com.careid.doctor/app_info')` in `android/app/src/main/kotlin/com/careid/doctor/MainActivity.kt` querying `PackageManager.getPackageInfo` and `AppVersionHelper.getAppVersion()` in `lib/core/utils/app_version_helper.dart`. Updated `DoctorProfileScreen` and `SupportAppInfoScreen` (including `showLicensePage`) to display the live installed version (`CareID Doctor App v1.0.0 (Build 1)` / `1.0.0 (Build 1)`).
- **Verification:** Verified on device in Profile (`05_profile_version.png`) and Help & Support (`10_help_support.png`), and via mocked `MethodChannel` unit/widget tests.

### Bug #11 — Notification Date Grouping, Unread Wording & Enum Labels
- **Root Cause:** `DoctorNotificationCenterScreen` hardcoded `dateGroup: _NotificationDateGroup.today`, rendered `'You have $_unreadCount unread message(s).'`, and displayed raw `n.notificationType!` (`LEGAL_CONSENT`).
- **Fix:** Added `NotificationFormatHelper` (`lib/core/utils/notification_format_helper.dart`) to convert `createdAt` to local calendar dates (`today` / `yesterday` / `earlier`), format enum labels (`LEGAL_CONSENT` -> `Legal Consent` / `Consentimiento legal`), and use `'unread notification'` / `'unread notifications'`.
- **Verification:** Verified on device (`03_notifications.png`: `Earlier` group with `2026-12-10` and `2026-12-09`, `'You have 3 unread notifications.'`) and via unit tests.

### Bug #12 — Doctor Initials, Cache Invalidation & Avatar Replacement
- **Root Cause:** `PatientAvatarHelper.getInitials('Dr. Sarah Jenkins, MD')` took `'Dr.'` and `'MD'` -> `'DM'`. `DoctorAvatarWidget` cached `_hasFetched` without tracking token changes. Six screens still referenced `assets/images/doctor_vance_avatar.png` and `DoctorNotificationCenterScreen` used `doctor_profile_avatar_topbar.png` with `'DR'` fallback.
- **Fix:** Updated `PatientAvatarHelper.getInitials` to strip leading honorifics (`Dr.`, `Prof.`, etc.) and trailing credentials (`MD`, `DO`, `DVM`, `PhD`, etc.). Updated `DoctorAvatarWidget` to track `_cachedToken` and refresh on account switches. Replaced all 6 `doctor_vance_avatar.png` usages and `DoctorNotificationCenterScreen` topbar avatar with `DoctorAvatarWidget`.
- **Verification:** `'SJ'` avatar verified across Dashboard (`01_initial.png`), Notification Center (`03_notifications.png`), Profile (`04_profile.png`), Professional Credentials (`08_professional_credentials.png`), Security & Privacy (`09_security_privacy.png`), and Help & Support (`10_help_support.png`).

### Bug #13 — Dashboard Layout, Live Queue Wrapping & Profile Stats
- **Root Cause:** `DoctorDashboardScreen` hardcoded `'Live\nQueue'` / `'View\nAll'` and lacked extra bottom scroll clearance above the protruding `Scan QR Code` button in `AppBottomNav`. `DoctorProfileScreen` hardcoded `'—'` for `Today's Patients`, `Completed`, and `Pending`.
- **Fix:** Removed `\n` from `'Live Queue'` / `'Pet Queue'` and `'View All'`, added `+ 32` bottom clearance in `DoctorDashboardScreen`, and wired `DoctorProfileScreen._loadProfileStats()` to `AppointmentService().getMyAppointments(limit: 100)`.
- **Verification:** Verified on device (`02_dashboard_scrolled.png`: `Live Queue`, `View All`, and `Create Treatment Offer` scrolling cleanly above `Scan QR Code`; `04_profile.png`: real stats `0`, `0`, `76`).

### Bug #14 — Biometrics Label, Credential Jurisdiction & CareID Casing
- **Root Cause:** `SecurityPrivacyScreen` hardcoded `'Use Face ID or Fingerprint'`; `ProfessionalCredentialsScreen` hardcoded US-only labels (`DEA License`, `NPDB: Letters`, `Personal NPI`, `EIN Number`) unconditionally; multiple screens used `'CAREiD'` instead of `'CareID'`.
- **Fix:** Used platform-aware biometric text (`'Use Biometric Authentication'` on Android, `'Use Face ID or Touch ID'` on iOS), added jurisdiction-aware neutral credential labels for non-US / unknown jurisdictions, and normalized all `'CAREiD'` UI strings to `'CareID'`.
- **Verification:** Verified `'Use Biometric Authentication'` on Android (`09_security_privacy.png`) and via widget tests.

### Bug #15 — Create Referral Self-Selection & Validation
- **Root Cause:** `CreateReferralScreen` contained a hardcoded `'Tap to re-select Dr. Sarah Jenkins, MD'` (`771bee09-3092-4599-9e76-fc31f97f7d05`) button and did not filter the logged-in doctor from `_searchDoctors`.
- **Fix:** Removed the hardcoded self-selection button in favor of `'Search above to select a receiving doctor'`, filtered `SessionService().getDoctorId()` from `_searchDoctors` results, and verified backend `ReferralService.createReferral` derives `referringDoctorId` from the JWT and rejects self-referrals.
- **Verification:** On device, `CreateReferralScreen` opens unselected (`16_create_referral.png`), searching `"Sarah"` returns no self-match (`17_search_self.png`), searching `"test"` returns `Dr. doctor test` (`18_search_other_doctor.png`), and submitting creates a persisted referral (`20_referral_sent.png`, `21_referrals_updated.png` showing `PENDING` incremented `6 -> 7`).

---

## Automated Verification Results

- **Backend Referral Jest Suite** (`npx jest src/modules/referral --passWithNoTests`):
  - **4/4 suites passed, 58/58 tests passed**
- **Flutter Static Analysis** (`flutter analyze` in `CAREID_doctor_app`):
  - **0 errors** (34 pre-existing info/warning items)
- **Flutter Regression Suite** (`flutter test test/doctor_bugs_9_to_15_test.dart`):
  - **10/10 tests passed**
- **APK Build** (`flutter build apk --debug --dart-define=USE_LOCAL_BACKEND=true`):
  - **Succeeded** (`build\app\outputs\flutter-apk\app-debug.apk`)
