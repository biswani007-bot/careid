# CareID Doctor Web Profile Photo & Patient App Cash Discount Stepper Fix Report

**Date:** 2026-12-20  
**Scope:** Strictly the two requested UI fixes (no backend, database, auth, or feature changes).

---

## 1. Issue 1 — Doctor Web Profile Photo Fix

### Root Cause
In `D:\careid\doctor_web\src\context\AuthContext.tsx`, `fetchAndSyncSession()` resolved `doctorMe.profilePhotoUrl` via `loadAuthenticatedPhotoUrl()`, which returned an ephemeral browser `blob:` URL, assigned it to `authUser.avatarUrl` / `authUser.sidebarAvatarUrl`, and persisted that dead `blob:` URL into `localStorage` via `authService.saveUserCache(authUser)`. Across page refreshes or new sessions, the cached `blob:` URL is invalid, producing broken sidebar avatars and falling back to initials on the profile card. Additionally:
- `loadAuthenticatedPhotoUrl()` did not accept `tokenOverride` during fresh logins before the token was read from storage.
- `PatientLayout.tsx` and `Sidebar.tsx` lacked `onError` fallback handlers.
- `ProfessionalProfilePage.tsx` did not invalidate the blob cache before `refreshUserSession()` after uploading a new photo.

### Modified Files (`D:\careid\doctor_web`)
- `src/context/AuthContext.tsx` — sanitizes stale `blob:` URLs out of cached user on boot; persists only the canonical URL (never ephemeral `blob:` URLs) in `localStorage`; passes `tokenOverride` into `loadAuthenticatedPhotoUrl`.
- `src/services/patientService.ts` — added optional `tokenOverride?: string` parameter to `loadAuthenticatedPhotoUrl`.
- `src/components/layout/PatientLayout.tsx` — added `avatarError` state + `onError` fallback to initials.
- `src/components/layout/Sidebar.tsx` — added `avatarError` state + `onError` fallback to initials.
- `src/pages/settings/ProfessionalProfilePage.tsx` — calls `invalidatePhotoCache()` before `await refreshUserSession()` after photo upload.

---

## 2. Issue 2 — Patient App Cash Discount 5-Step Progress Indicator Alignment

### Root Cause
In `D:\careid\CAREID_patient_app\lib\features\insurance\presentation\pages\cash_discount_options_page.dart` (`_buildStepIndicator`), progress bars used uneven `margin: EdgeInsets.only(right: i < labels.length - 1 ? 6 : 0)` (shifting bars 0–3 left by 3dp while bar 4 had no right margin), and the `Column` / `Text` lacked explicit center alignment.

### Modified Files (`D:\careid\CAREID_patient_app`)
- `lib/features/insurance/presentation/pages/cash_discount_options_page.dart` — wrapped each step's bar and label in symmetric `padding: const EdgeInsets.symmetric(horizontal: 3)`, `Column(crossAxisAlignment: CrossAxisAlignment.center)`, `width: double.infinity` bar, and `Text(..., softWrap: false, textAlign: TextAlign.center)`.
- `test/cash_discount_stepper_alignment_test.dart` — new responsive test covering `360×800`, `393×852`, and `412×915`.

---

## 3. Build & Verification Results

| Component | Check | Result |
|---|---|---|
| Doctor Web | `tsc -b && vite build` (`VITE_API_BASE_URL=https://careapi.vnvision.in`) | **PASS (0 errors)** |
| Patient App | `flutter analyze lib/features/insurance/presentation/pages/cash_discount_options_page.dart` | **PASS (0 errors)** (2 pre-existing `Share.shareXFiles` deprecation infos) |

---

## 4. Doctor Web Production Deployment

- **Backup:** `/www/wwwroot/careid/backups/docweb_pre_photo_fix_20261220_154128.tar.gz`
- **Target:** `/www/wwwroot/careiddoc.vnvision.in`
- **Health Check:** `GET https://careiddoc.vnvision.in/` → **`200`**
- Backend was **NOT** redeployed or restarted.

---

## 5. Patient App Release Build & Installation

- **Package:** `com.example.care_id_doctor_app`
- **Output:** `D:\careid\release_builds\patient_app\CareID_Patient_ARM64_Release.apk` (`52.4 MB`)
- **Installed Version:** **`versionCode=20`**, `versionName=1.0.0`, signature `[aeff44f]` preserved
- **Status:** **INSTALLED & VERIFIED** in place on `0025565BN000479` via `adb install -r`

---

## 6. Screenshot Verification & Limitations

- Authenticated live screenshots of Doctor Web My Profile / sidebar and Patient App Cash Discount Requests were not captured autonomously during this run; all builds passed and Doctor Web is live with HTTP `200`.
