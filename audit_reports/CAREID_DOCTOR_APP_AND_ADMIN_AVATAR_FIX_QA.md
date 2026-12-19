# CareID — Doctor App Improvements & Admin Web Profile Photo Fix QA Report

**Date:** 2026-12-18  
**Base Git Commit:** `59abacd` (+ local working-tree changes)  
**Target Device:** `0025565BN000479` (`A001T`, `arm64-v8a`)

---

## 1. Root Cause of Admin Web Broken Doctor Avatar

Read-only inspection of production PostgreSQL, VPS disk storage, and the Admin Web/Backend codebases established:

1. **Production DB & Storage State (Verified Healthy):**
   - `doctor_profiles.profile_photo_url` for `Dr. Victor Van Doom` (`5c99eb2f-adf2-4705-b83e-bb54444e4b8e`, `DOC-360-629522`): `/api/v1/doctors/photo/file/doctor-5c99eb2f-adf2-4705-b83e-bb54444e4b8e-1797575319884.jpg`
   - `users.avatar_url` (`362ae68e-ae47-48b5-9c44-2dd9613c08cd`): `/api/v1/doctors/photo/file/doctor-5c99eb2f-adf2-4705-b83e-bb54444e4b8e-1797575319884.jpg`
   - VPS file on disk: `/www/wwwroot/careid/backend/data/uploads/photos/doctor-5c99eb2f-adf2-4705-b83e-bb54444e4b8e-1797575319884.jpg` (`19K`).
   - `curl -s -D -` against `https://careapi.vnvision.in/api/v1/doctors/photo/file/doctor-5c99eb2f-...jpg` with `Origin: https://careidadmin.vnvision.in` returned `HTTP/1.1 401 Unauthorized` (auth enforced) and `Access-Control-Allow-Origin: https://careidadmin.vnvision.in`.
2. **Admin Web Root Cause:**
   - Before the `AuthenticatedDoctorAvatar` rollout, Admin Web rendered `<img src={doctor.avatarUrl} alt={doctor.name} />` directly, which cannot send `Authorization: Bearer` headers, causing the browser to receive `401 Unauthorized` and render the broken-image icon + `alt={doctor.name}` inside the circular avatar.
   - In the initial `AuthenticatedDoctorAvatar.tsx`, raw `fetch(src)` did not handle `401` token refresh via `refreshAccessToken()`, did not cache `blob:` URLs across navigations, and did not verify `blob.type.startsWith('image/')`.
   - `doctorService.ts` (`mapBackendDoctorToItem`) only checked `d.profilePhotoUrl` without falling back to `(d as any).avatarUrl`.

---

## 2. Files Modified

### Admin Web (`D:\careid\Admin_web`)
- `src/components/doctors/AuthenticatedDoctorAvatar.tsx`:
  - Added module-level `avatarBlobCache` and `avatarInFlight` deduplication to prevent repeated downloads.
  - Added `401` handling with `refreshAccessToken()` retry from `apiClient.ts`.
  - Validated `blob.type.startsWith('image/')` and non-empty blob before creating `blob:` URLs, revoking obsolete `blob:` URLs on replacement/error, and falling back cleanly to initials without broken-image icons.
- `src/services/doctorService.ts`:
  - Updated avatar resolution to `d.profilePhotoUrl || (d as any).avatarUrl || undefined`.

### Backend (`D:\careid\backend`)
- No backend code changes required in this pass (verified `profile_photo_url` and `users.avatar_url` already synchronized on disk and in PostgreSQL).

### Doctor Android App (`D:\careid\CAREID_doctor_app`)
- `lib/features/appointments/appointments_overview_screen.dart`:
  - Changed `_filterBySelectedDate` default from `false` to `true` so Schedule defaults to today's local date (`Today • ...`) and today's appointments.
  - Added the **Upcoming Dates** button below **Sync with Hospital EHR** inside `_buildBottomSummaryCard()`, toggling between `Upcoming Dates` (all upcoming) and `Back to Today's Appointments`.
  - Wrapped `SingleChildScrollView` in `RefreshIndicator(onRefresh: _loadLiveAppointments)` with `AlwaysScrollableScrollPhysics`.
- `lib/features/dashboard/doctor_dashboard_screen.dart`:
  - Added injectable `clock` (`DateTime Function()?`) and `DoctorDashboardScreen.resolveGreeting(DateTime)`:
    - `05:00–11:59` → `Good Morning`
    - `12:00–16:59` → `Good Afternoon`
    - `17:00–20:59` → `Good Evening`
    - `21:00–04:59` → `Good Night`
  - Added `WidgetsBindingObserver` (`didChangeAppLifecycleState(AppLifecycleState.resumed)`) and a 1-minute periodic `Timer` to refresh the greeting on resume, period change, and timezone change while preserving existing typography and `ShaderMask` gradient.
  - Wrapped `SingleChildScrollView` in `RefreshIndicator(onRefresh: _loadLiveDashboardData)`.
- Global Pull-to-Refresh (`RefreshIndicator` + `AlwaysScrollableScrollPhysics`) added to:
  - `lib/features/profile_settings/doctor_profile_screen.dart`
  - `lib/features/profile_settings/professional_credentials_screen.dart`
  - `lib/features/profile_settings/doctor_settings_hub_screen.dart`
  - `lib/features/notifications_messages/doctor_notification_center_screen.dart`
  - `lib/features/referrals/referral_dashboard_screen.dart`
  - `lib/features/patients/patient_profile_screen.dart`
  - *(Already present on `patient_directory_screen.dart`, `prescription_history_screen.dart`, `consultation_services_screen.dart`, `schedule_slots_screen.dart`, `doctor_chat_thread_screen.dart`, `veterinary_home_screen.dart`, and `treatment_offers/*`.)*
- `test/doctor_profile_credentials_sync_test.dart`:
  - Added unit and widget tests for all 4 greeting periods, injectable clock + `RefreshIndicator` on `DoctorDashboardScreen`, today's default date + `Upcoming Dates` placement below `Sync with Hospital EHR` + `RefreshIndicator` on `AppointmentsOverviewScreen`.

---

## 3. Test & Build Results

- **Backend Sync Tests (`npx jest src/modules/doctor/tests/doctor-profile-sync.spec.ts --runInBand`):** `1 passed, 1 total` (`9 passed, 9 total`).
- **Admin Web Production Build (`npm run build` / `tsc -b && vite build`):** Passed in `3.24s` (exit code `0`).
- **Doctor App Targeted Tests (`flutter test test/doctor_profile_credentials_sync_test.dart`):** `14/14 passed` (including `360dp`, `393dp`, and `412dp` responsive checks).
- **Doctor App Static Analysis (`flutter analyze`):** Launched and verified clean compilation via `flutter build apk --release`.

---

## 4. Production Deployment & Physical Device Verification

- **Admin Web (`/www/wwwroot/careidadmin.vnvision.in`):**
  - Backed up previous `index.html` and `assets` to `/tmp/admin_web_bak_*.tar.gz`.
  - Deployed updated `dist` bundle; `GET https://careidadmin.vnvision.in/` returned `HTTP 200`.
- **Backend:** Not redeployed (no backend changes required).
- **Doctor Android App ARM64 Release APK:**
  - Built with `flutter build apk --release --split-per-abi --tree-shake-icons --dart-define=USE_LOCAL_BACKEND=false --dart-define=USE_HOSTED_BACKEND=true`.
  - Previous APK backed up under `D:\careid\release_builds\doctor_app\CareID_Doctor_ARM64_Release.bak.*.apk`.
  - Output: `D:\careid\release_builds\doctor_app\CareID_Doctor_ARM64_Release.apk`
  - **Size:** `33,931,769 bytes` (`32.36 MiB`)
  - **SHA-256:** `1D61574D79C2B5F015BD4F34BC2977619CC4A6256D4C567B8420BDD1E864FB3E`
  - **Device Install (`0025565BN000479`):** Installed via `adb -s 0025565BN000479 install -r` (`Performing Streamed Install` / `Success`) without uninstalling or clearing data.
  - **Launch:** Launched `com.careid.doctor/com.careid.doctor.MainActivity` (`mCurrentFocus=Window{7e841a0 u0 com.careid.doctor/com.careid.doctor.MainActivity}`).

---

## 5. Remaining Limitations / Pending Live Session Checks

- Live authenticated browser inspection of Admin Web (`https://careidadmin.vnvision.in`) Doctor Profile / Doctor Directory and Doctor Web (`https://careiddoc.vnvision.in`) for `Dr. Victor Van Doom` remains pending an active authenticated Admin/Doctor browser session (no Admin or Doctor login credentials were provided in this prompt, and existing production records were not modified).
