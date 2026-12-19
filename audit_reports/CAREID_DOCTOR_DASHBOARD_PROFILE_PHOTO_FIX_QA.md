# CareID — Doctor App Dashboard Header Profile Photo Fix QA Report

**Date:** 2026-12-19  
**Doctor App:** `D:\careid\CAREID_doctor_app` (`com.careid.doctor`, `versionCode=2009`, `USE_LOCAL_BACKEND=false`)  
**Production API:** `https://careapi.vnvision.in/api/v1`  
**Physical Android Device:** `0025565BN000479`  
**Backend Modified:** No  
**Status:** **IMPLEMENTED, TESTED, BUILT, INSTALLED & VERIFIED**

---

## 1. Root Cause

The backend already returned the authenticated doctor's `profilePhotoUrl` via `GET /api/v1/doctors/me`. The intermittent `VD` initials fallback in the Home Dashboard header was caused by a caching race in `D:\careid\CAREID_doctor_app\lib\core\widgets\doctor_avatar_widget.dart`:

1. **Premature `_hasFetched = true` Lock:** `_load()` set `DoctorAvatarWidget._hasFetched = true` **before** calling `DoctorService().getMyProfile()`, and swallowed any exception in `catch (_) {}`. If the initial request failed transiently (e.g., cold start or before token initialization), `_cachedPhotoUrl` remained `null` and was never retried for the rest of the session.
2. **No Sync from Dashboard Profile Fetch:** `DoctorDashboardScreen._loadLiveDashboardData()` already fetched `profileRes = await DoctorService().getMyProfile()`, but never synced `profileRes.profilePhotoUrl` into `DoctorAvatarWidget`.
3. **No In-Flight Deduplication or Immediate Cache Hydration:** `initState()` did not seed state from static cache, and concurrent `_load()` calls were not deduplicated.

---

## 2. Files Modified / Added (`D:\careid\CAREID_doctor_app`)

1. `lib/core/widgets/doctor_avatar_widget.dart`
   - Added `DoctorAvatarWidget.syncFromProfile({photoUrl, doctorName, authToken})` to update the shared avatar cache directly from an already-fetched profile and notify listeners only when values change.
   - Seeded `_photoUrl`, `_doctorName`, and `_authToken` in `initState()` from the static cache.
   - Guarded `_load()` against null/empty tokens so unauthenticated requests are not fired.
   - Moved `_hasFetched = true` to run **only after** `getMyProfile()` succeeds; on error, `_hasFetched` stays `false` so subsequent loads retry cleanly.
   - Deduplicated concurrent fetches via `_inFlightFetch` and cleared cached photo/name when the auth token changes or `invalidateCache()` is called.
2. `lib/features/dashboard/doctor_dashboard_screen.dart`
   - Called `DoctorAvatarWidget.syncFromProfile(...)` inside `_loadLiveDashboardData()` whenever `profileRes != null`.
3. `test/doctor_dashboard_profile_photo_test.dart` (New)
   - Added widget tests covering authenticated photo rendering (`Authorization: Bearer <token>`, `BoxFit.cover`, `ClipOval`, `ValueKey`), cache key refresh on photo change, and initials fallback when `photoUrl` is `null`.

---

## 3. Verification Results

### Flutter Analyze & Tests
- `flutter analyze lib/core/widgets/doctor_avatar_widget.dart lib/features/dashboard/doctor_dashboard_screen.dart test/doctor_dashboard_profile_photo_test.dart`:
  - **0 errors** (1 pre-existing `unused_element` warning on `_buildPendingTasksSection` at line 1881)
- `flutter test test/doctor_dashboard_profile_photo_test.dart test/doctor_dashboard_ui_refinement_test.dart test/recently_viewed_patient_photo_test.dart`:
  - **11/11 tests passed**

### Build & Physical Device Install (`0025565BN000479`)
- **Command:** `flutter build apk --release --target-platform android-arm64 --build-number=2009 --dart-define=USE_LOCAL_BACKEND=false`
- **APK:** `D:\careid\CAREID_doctor_app\build\app\outputs\flutter-apk\app-release.apk` (`41.5MB`, `201.7s`)
- **Install:** `adb -s 0025565BN000479 install -r ...` → **Success** (`versionCode=2009`, `versionName=1.0.0`, existing app data preserved)
- **Live Device Verification:** Relaunched `com.careid.doctor` on `0025565BN000479`; the top-left header avatar displayed the logged-in doctor's uploaded profile photo cleanly without reverting to `VD`. All other dashboard UI elements (greeting, stats, Find Patient, Scan QR, 2×2 gradient grid, bottom navigation) remain intact.
- **Screenshot:** `C:\Users\biswa\.gemini\antigravity\brain\5ca46284-2234-4c89-8f0e-ee56051cd926\scratch\doctor_header_photo_after.png`

---

## 4. Remaining Limitations

- None. All requested checks pass in automated tests and on the physical Android device without backend modifications.
