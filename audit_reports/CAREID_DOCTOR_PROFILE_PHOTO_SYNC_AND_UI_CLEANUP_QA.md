# CareID Doctor App — Credential UI Cleanup & Profile Photo Synchronization QA Report

**Date:** 2026-12-18  
**Base Git Commit:** `59abacd` (`fix(doctor-web): route Email OTP verification and resend in OtpLayout`, plus local working-tree changes)  
**Target Device:** `0025565BN000479` (`A001T`, `arm64-v8a`)

---

## 1. Root Cause of JPEG Rejection & Cross-Platform Photo Desync

1. **JPEG / File-Upload Rejection (`"Only JPG and PNG image files are supported"`):**
   - In `CAREID_doctor_app/lib/data/services/careid_api_services.dart`, `uploadDoctorPhoto()` and `uploadRegistrationPhoto()` called `http.MultipartFile.fromBytes('file', bytes, filename: fileName)` without specifying `contentType`, causing Dart's `http` package to send `Content-Type: application/octet-stream`.
   - On the backend, `doctor.service.ts` (`uploadDoctorPhoto`) strictly checked `if (!['image/jpeg', 'image/png'].includes(mime))` before inspecting the image buffer, rejecting `application/octet-stream` (and `image/jpg`) with `BadRequestException('Only JPG and PNG image files are supported')`.
2. **Admin Web Protected-Image Authentication Gap:**
   - `GET /api/v1/doctors/photo/file/:filename` is on `DoctorController` (`@UseGuards(AuthGuard('jwt'), RolesGuard)`). While Doctor Web uses `loadAuthenticatedPhotoUrl()` (`Authorization: Bearer <token>` -> `blob:` URL) and Doctor App passes `authToken` in `NetworkImage` headers, Admin Web rendered plain `<img src={doctor.avatarUrl} />` tags without Bearer headers.
3. **Doctor App Avatar Cache & Refresh Gap:**
   - `DoctorAvatarWidget` did not notify mounted instances (Dashboard, Profile, Credentials) when `invalidateCache()` ran, and `DoctorSettingsHubScreen` did not pass `authToken` to `PatientAvatarHelper.buildAvatar()` or refresh if the user uploaded a photo and navigated back without tapping `Save Changes`.
4. **Canonical Field Sync:**
   - `uploadDoctorPhoto()` updated `doctor_profiles.profile_photo_url` without syncing `users.avatar_url`.

---

## 2. Modified Files

### Doctor Android App (`D:\careid\CAREID_doctor_app`)
- `lib/features/profile_settings/professional_credentials_screen.dart`:
  - Removed `DEGREE_CERTIFICATE` (`Degree Certificate`) and `BOARD_CERTIFICATE` (`Board Certificate`) from the **Update Clinical Credentials** dropdown, retaining only `Medical License`, `Government ID`, and `Affiliation Letter`.
  - Removed the `Request License / Council Update` button and `_showCredentialEditRequestDialog` from the bottom sheet.
- `lib/data/services/careid_api_services.dart`:
  - Added `DoctorService.detectAllowedImageFormat(bytes, fileName)` validating JPEG (`FF D8 FF`) and PNG (`89 50 4E 47`) magic bytes and rejecting unsupported files with `"Only JPG, JPEG and PNG image files are supported."`.
  - Updated `uploadDoctorPhoto()` and `uploadRegistrationPhoto()` to set explicit `http.MediaType('image', 'jpeg')` or `http.MediaType('image', 'png')` on `http.MultipartFile.fromBytes`.
- `lib/features/profile_settings/edit_doctor_profile_screen.dart`:
  - Validated picked image bytes with `DoctorService.detectAllowedImageFormat()`, tracked `_photoUpdated`, returned `_photoUpdated` on back navigation, and called `DoctorAvatarWidget.invalidateCache(newPhotoUrl: updated.profilePhotoUrl)`.
- `lib/core/widgets/doctor_avatar_widget.dart`:
  - Added `ValueNotifier<int> cacheVersion` and listener so all mounted `DoctorAvatarWidget` instances immediately update after photo upload.
- `lib/features/profile_settings/doctor_settings_hub_screen.dart`:
  - Passed `authToken` and `PatientAvatarHelper.resolvePhotoUrl(_livePhotoUrl)` to `PatientAvatarHelper.buildAvatar()`, and refreshed `_loadLiveDoctorProfile()` on return from `EditDoctorProfileScreen`.
- `test/doctor_profile_credentials_sync_test.dart`:
  - Added unit and widget tests for JPG/JPEG/PNG magic-byte validation, unsupported format rejection, `DoctorAvatarWidget.invalidateCache`, bottom-sheet cleanup verification, and 360dp/393dp/412dp responsive rendering.

### Backend (`D:\careid\backend`)
- `src/modules/doctor/application/use-cases/doctor.service.ts`:
  - Updated `uploadDoctorPhoto()` to accept `image/jpeg`, `image/jpg`, `image/png`, and `application/octet-stream` only when `validateImageBuffer(file.buffer)` confirms genuine JPEG or PNG bytes, throwing `BadRequestException('Only JPG, JPEG and PNG image files are supported.')` otherwise.
  - Synced `users.avatarUrl` alongside `doctor_profiles.profile_photo_url` on photo upload.
- `src/modules/doctor/tests/doctor-profile-sync.spec.ts`:
  - Added tests for `.jpeg` (`application/octet-stream` & `image/jpeg`), `.png` (`image/png`), unsupported MIME/corrupt buffer rejection, `>2MB` size rejection, unauthorized user rejection, and `users.avatarUrl` synchronization.

### Admin Web (`D:\careid\Admin_web`)
- `src/components/doctors/AuthenticatedDoctorAvatar.tsx` (new):
  - Fetches `/api/v1/` doctor photo URLs with `Authorization: Bearer <token>` into `blob:` URLs, falling back to initials if empty or unavailable.
- `src/components/doctors/AdminDoctorProfile.tsx` & `src/components/doctors/AdminDoctorDirectory.tsx`:
  - Replaced plain `<img>` / initials blocks with `<AuthenticatedDoctorAvatar />`, preserving avatar sizing and the verified check badge.

### Doctor Web (`D:\careid\doctor_web`)
- No source code changes required; `AuthContext.tsx` (`loadAuthenticatedPhotoUrl(doctorMe.profilePhotoUrl)`) already fetches `/api/v1/doctors/photo/file/:filename` with Bearer auth and uses unique timestamped filenames (`doctor-<id>-<timestamp>.<ext>`) for cache busting on reload.

---

## 3. Supported Image Formats

| Extension | Magic Bytes | Multipart MIME Type | Backend Storage |
|---|---|---|---|
| `.jpg` | `FF D8 FF` | `image/jpeg` | `data/uploads/photos/doctor-<id>-<ts>.jpg` |
| `.jpeg` | `FF D8 FF` | `image/jpeg` | `data/uploads/photos/doctor-<id>-<ts>.jpg` |
| `.png` | `89 50 4E 47 0D 0A 1A 0A` | `image/png` | `data/uploads/photos/doctor-<id>-<ts>.png` |

---

## 4. Test & Build Results

- **Backend Sync Tests (`npx jest src/modules/doctor/tests/doctor-profile-sync.spec.ts --runInBand`):** `1 passed, 1 total` (`9 passed, 9 total`).
- **Backend Production Build (`npm run build` / `nest build`):** Passed (exit code `0`).
- **Admin Web Production Build (`npm run build` / `tsc -b && vite build`):** Passed in `3.15s` (exit code `0`).
- **Doctor App Targeted Tests (`flutter test test/doctor_profile_credentials_sync_test.dart`):** `11/11 passed`:
  - `DoctorProfile` primary facility & certifications mapping (`2` tests)
  - JPG/JPEG/PNG magic-byte validation & unsupported rejection (`1` test)
  - `DoctorAvatarWidget.invalidateCache` cache-version increment (`1` test)
  - Credentials bottom sheet shows only `Medical License`, `Government ID`, `Affiliation Letter` and no `Request License / Council Update` (`1` test)
  - Responsive layout at `360dp`, `393dp`, `412dp` (`6` tests)

---

## 5. Production Deployment & Physical Device Status

- **Production Backend (`/www/wwwroot/careid/backend`, PM2 `careid-backend`):**
  - Previous `dist` backed up; `.env` preserved; `pm2 restart careid-backend` succeeded (`online`, PID `74866`).
  - `GET https://careapi.vnvision.in/api/v1/doctors/specialties` returned `HTTP 200`.
- **Production Admin Web (`/www/wwwroot/careidadmin.vnvision.in`):**
  - Previous `index.html` and `assets` backed up; updated bundle deployed; `GET https://careidadmin.vnvision.in/` returned `HTTP 200`.
- **Doctor Android App ARM64 Release APK:**
  - Built with `flutter build apk --release --split-per-abi --tree-shake-icons --dart-define=USE_LOCAL_BACKEND=false --dart-define=USE_HOSTED_BACKEND=true`.
  - Previous APK backed up under `D:\careid\release_builds\doctor_app\CareID_Doctor_ARM64_Release.bak.*.apk`.
  - Output: `D:\careid\release_builds\doctor_app\CareID_Doctor_ARM64_Release.apk`
  - **Size:** `33,931,733 bytes` (`32.36 MiB`)
  - **SHA-256:** `7B61385F0F01208C23AF6A7881E4B0DF83CFDE77E2B84EFB5D845A3CB8F38208`
  - **Device Install (`0025565BN000479`):** `adb -s 0025565BN000479 install -r` succeeded (`Performing Streamed Install` / `Success`) without uninstalling or clearing app data.
  - **App Launch:** Launched `com.careid.doctor/com.careid.doctor.MainActivity` (`mCurrentFocus=Window{a8d4fb2 u0 com.careid.doctor/com.careid.doctor.MainActivity}`).

---

## 6. Remaining Verification / Pending Items

- **Live Authenticated Cross-Platform Photo Upload & Restart Verification:** Pending manual sign-in with an authorized disposable doctor test account on device `0025565BN000479`, Admin Web (`https://careidadmin.vnvision.in`), and Doctor Web (`https://careiddoc.vnvision.in`), as no live doctor test credentials/OTP session were executed during this run to avoid altering verified production doctor accounts.
