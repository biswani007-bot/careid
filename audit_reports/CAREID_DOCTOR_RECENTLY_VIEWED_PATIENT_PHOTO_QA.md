# CareID — Doctor App Recently Viewed Patient Photo Fix QA Report

**Date:** 2026-12-19  
**Doctor App:** `D:\careid\CAREID_doctor_app` (`com.careid.doctor`, `versionCode=2008`, `USE_LOCAL_BACKEND=false`)  
**Production API:** `https://careapi.vnvision.in/api/v1`  
**Physical Android Device:** `0025565BN000479`  
**Backend Modified:** No  
**Status:** **IMPLEMENTED, TESTED, BUILT, INSTALLED & VERIFIED**

---

## 1. Root Cause

The backend (`backend/src/modules/doctor/application/use-cases/doctor.service.ts`) **already** returns `photoUrl` in `GET /api/v1/doctors/patients/:id` (line 2507) and `GET /api/v1/doctors/patients` (line 2036), while keeping `photoUrl: null` for family-member subjects (line 2088) to preserve clinical identity isolation.

Two defects in `D:\careid\CAREID_doctor_app\lib\features\dashboard\doctor_dashboard_screen.dart` prevented Recently Viewed from displaying uploaded patient profile photos:

1. **Photo Mapping Omission (`_loadLiveDashboardData`, lines 483–502):** When resolving `recentIds` via `DoctorService().getPatientById(id)`, the `Patient(...)` instance was constructed without reading `raw['photoUrl']` / `raw['avatarUrl']` / `raw['profilePhotoUrl']` into `avatarUrl`.
2. **Avatar Rendering Defect (`_buildRecentlyViewedSection`, lines 2089–2118):** The widget rendered a hardcoded initials `Container` + `Text` circle instead of using `PatientAvatarHelper.buildAvatar(...)` (which handles authenticated `Image.network` with `Authorization: Bearer <token>`, `ValueKey`, `ClipOval`, `BoxFit.cover`, and graceful initials fallback).

---

## 2. Files Modified / Added (`D:\careid\CAREID_doctor_app`)

1. `lib/features/dashboard/doctor_dashboard_screen.dart`
   - Extracted `photoUrl` (with fallback to `avatarUrl` / `profilePhotoUrl`, ignoring empty or `'null'` strings) when building `Patient` objects in the `recentIds` lookup loop.
   - Replaced the hardcoded initials circle inside `_buildRecentlyViewedSection` with `ClipOval` wrapping `PatientAvatarHelper.buildAvatar(name: name, photoUrl: patient.avatarUrl, radius: 30, backgroundColor: bg, textColor: textColor, fontSize: 16)`.
   - Preserved existing `64×64` border ring, spacing, horizontal scrolling, patient names, CareID subtitle, and tap navigation.
2. `test/recently_viewed_patient_photo_test.dart` (New)
   - Added widget tests verifying:
     - Authenticated `Image.network` with `Authorization: Bearer <token>`, `BoxFit.cover`, `ClipOval`, and `ValueKey`.
     - Fallback to initials when `photoUrl` is `null`, empty, `'null'`, or an `assets/` path.
     - Distinct `ValueKey` per patient photo URL/version (no identity mixing & automatic cache refresh).

---

## 3. Verification Results

### Flutter Analyze & Tests
- `flutter analyze lib/features/dashboard/doctor_dashboard_screen.dart test/recently_viewed_patient_photo_test.dart test/doctor_dashboard_ui_refinement_test.dart`:
  - **0 errors** (1 pre-existing `unused_element` warning on `_buildPendingTasksSection` at line 1876)
- `flutter test test/recently_viewed_patient_photo_test.dart test/doctor_dashboard_ui_refinement_test.dart`:
  - **8/8 tests passed**

### Build & Physical Device Install (`0025565BN000479`)
- **Command:** `flutter build apk --release --target-platform android-arm64 --build-number=2008 --dart-define=USE_LOCAL_BACKEND=false`
- **APK:** `D:\careid\CAREID_doctor_app\build\app\outputs\flutter-apk\app-release.apk` (`41.5MB`, `185.0s`)
- **Install:** `adb -s 0025565BN000479 install -r ...` → **Success** (`versionCode=2008`, `versionName=1.0.0`, existing app data preserved)
- **Live Device Check:** Launched `com.careid.doctor`, scrolled to **Recently Viewed**; cards rendered cleanly with `PatientAvatarHelper` (note: uppercase initials normalized as expected for patients without uploaded photos, zero layout overlap). Screenshot captured locally (`doctor_recently_viewed_after.png`, omitted from report prose to avoid exposing patient names/IDs).

---

## 4. Remaining Issues

- Existing production patient accounts shown in Recently Viewed currently do not have uploaded photos; no real patient photos were modified during QA. Authenticated photo loading, `BoxFit.cover`, `ClipOval`, and cache-busting keys are verified via automated widget tests.
