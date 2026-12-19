# CareID Patient App — Consent Management Bottom Nav & Doctor Avatar Fix QA Report

**Date:** 2026-12-18  
**Project Root:** `D:\careid`  
**Patient App:** `D:\careid\CAREID_patient_app`  
**Production API:** `https://careapi.vnvision.in/api/v1`  
**Target Device:** `0025565BN000479` (`com.example.care_id_doctor_app`)  

---

## 1. Root Cause of Both Issues

1. **Incorrect Bottom Navigation Highlighting (Records instead of Profile):**
   - Both `ProfileSettingsHubPage` (`profile_settings_hub_page.dart:893`) and `SecurityPrivacyControlsPage` (`security_privacy_controls_page.dart:1350`) open `ManageSharedAccessPage` (`AppRoutes.manageSharedAccess`) from the **Profile** tab.
   - `CareIDBottomNavBar` (`care_id_bottom_nav_bar.dart:275-301`) maps `0=Home`, `1=Records`, `2=Doctor`, `3=Profile`.
   - `ManageSharedAccessPage` (`manage_shared_access_page.dart:609`) previously hardcoded `CareIDBottomNavBar(currentIndex: 1)` (Records), causing the Records tab to highlight instead of Profile.
2. **Missing Doctor Profile Photos & Duplicate Doctor Entries in Add Verified Doctor:**
   - The backend `GET /doctors/search?q=...` endpoint (`doctor.service.ts:71, 1022–1026`) already returns `profilePhotoUrl` on each `DoctorProfileFullResponseDto`.
   - `ManageSharedAccessPage._openAddDoctorSheet()` (`manage_shared_access_page.dart:370-376`) ignored `profilePhotoUrl` and rendered a hardcoded `CircleAvatar` displaying the first letter (`'D'`).
   - `runSearch` did not deduplicate `res.data!` by `id`, so any duplicate entries with the same doctor `id` would appear multiple times.

---

## 2. Modified Files

1. **[manage_shared_access_page.dart](file:///D:/careid/CAREID_patient_app/lib/features/qr/presentation/pages/manage_shared_access_page.dart):**
   - Added `final int originTabIndex;` (default `3`, Profile) and passed `currentIndex: widget.originTabIndex` to `CareIDBottomNavBar`.
   - Replaced the hardcoded `'D'` `CircleAvatar` in `_openAddDoctorSheet()` with `CareIDAvatarImage` (inside a 40×40 `#E8DDFF` circular frame) reading `profilePhotoUrl`, `avatarUrl`, `profile_photo_url`, or `user.avatarUrl` / `user.profilePhotoUrl`, with a default `Icons.person` (`#28006D`) fallback placeholder.
   - Added `id`-based deduplication in `runSearch` (`seenIds` set on `d['id']`) without merging distinct doctors who share the same name.
2. **[care_id_avatar_image.dart](file:///D:/careid/CAREID_patient_app/lib/core/widgets/care_id_avatar_image.dart):**
   - Added `loadingBuilder` to `Image.network` calls so the default/custom placeholder renders cleanly while a photo is loading.
3. **[consent_management_nav_and_avatar_test.dart](file:///D:/careid/CAREID_patient_app/test/consent_management_nav_and_avatar_test.dart) (New):**
   - Added regression widget tests covering Profile tab highlight (`currentIndex == 3`), existing active grants/revocation UI, `CareIDAvatarImage` rendering, ID-based deduplication vs same-name distinct doctors, 404 image fallback, search, `Select` -> `Grant Medical Access` flow, and responsive viewports (`360dp`, `393dp`, `412dp`).

---

## 3. Doctor Photo API Mapping & Default Avatar Behavior

- **API Mapping:** `GET /doctors/search?q=...` -> `profilePhotoUrl` (handled via `CareIDAvatarImage` with `Authorization: Bearer <token>` header for both full `https://` URLs and relative `/api/v1/...` paths; no tokens in URLs or logs).
- **Default Avatar & Error Handling:** When `avatarUrl` is null/empty, loading (`loadingProgress != null`), or fails to load (e.g., HTTP `404` via `errorBuilder`), `CareIDAvatarImage` renders the `#E8DDFF` circular placeholder with `Icons.person` (`#28006D`).
- **Backend Changes:** None required (`doctor.service.ts` already returns `profilePhotoUrl`).

---

## 4. Navigation Changes

- `ManageSharedAccessPage` defaults `originTabIndex = 3` (Profile) and passes `currentIndex: widget.originTabIndex` to `CareIDBottomNavBar`.
- `CareIDBottomNavBar` and all other screens (`Home`, `Records`, `Doctor`, `Profile`) remain unchanged.

---

## 5. Test & Analysis Results

- **Static Analysis:**
  - `flutter analyze lib/core/widgets/care_id_avatar_image.dart lib/features/qr/presentation/pages/manage_shared_access_page.dart`: `0` errors (`0` issues in `care_id_avatar_image.dart`; `6` pre-existing warnings/infos in `manage_shared_access_page.dart`).
- **Regression & Overflow Tests (`flutter test test/consent_management_nav_and_avatar_test.dart test/manage_shared_access_overflow_test.dart`):**
  - **4/4 passed:**
    1. `ManageSharedAccessPage` highlights Profile (`currentIndex == 3`) instead of Records (`1`) and renders active consent grants (`Revoke Access`).
    2. `Add Verified Doctor` renders `CareIDAvatarImage` (no hardcoded `'D'`), deduplicates identical doctor IDs while preserving distinct doctors with the same name, handles 404 image fallback without crashing, filters via search, and completes `Select` -> `Grant Medical Access` -> `POST /security/consents/grant`.
    3. Zero overflow at `360dp`, `393dp`, and `412dp` widths (both main page and `Add Verified Doctor` bottom sheet).
    4. Existing `manage_shared_access_overflow_test.dart` passed.

---

## 6. APK Build & Installation Status

- **Build Command:** `flutter build apk --release --target-platform android-arm64 --dart-define=USE_LOCAL_BACKEND=false`
  - **Result:** Succeeded (`build\app\outputs\flutter-apk\app-release.apk`, `54,152,157` bytes / `51.6 MB`, ARM64, targeting `https://careapi.vnvision.in/api/v1`).
- **Install Command:** `adb -s 0025565BN000479 install -r build\app\outputs\flutter-apk\app-release.apk`
  - **Result:** `Performing Streamed Install: Success` (app data preserved; app launched on device).

---

## 7. Remaining Verification Requirements

- **Live Authenticated Device Walkthrough:** App is installed and launched on `0025565BN000479`; authenticated manual OTP sign-in and live visual verification of `Profile → Consent Management → Manage Access → Add Doctor` against production doctor accounts remains pending manual session authentication on the device.
