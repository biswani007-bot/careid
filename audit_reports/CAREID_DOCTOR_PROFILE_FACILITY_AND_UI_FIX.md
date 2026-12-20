# CareID — Doctor App Primary Facility, License Status Removal & 360dp Overflow Fix

**Date:** 2026-12-20  
**Scope:** Strictly limited to:
1. Primary Facility synchronization in Doctor App → Profile → Professional Info → Hospital Affiliations.
2. Removal of the red **License Status** card (`License Status`, `Verified Active Medical License`, `Renew Now`) from Doctor App → Profile → Professional Info.
3. Fixing the `28px` RenderFlex overflow in Doctor App → Patient Profile at `360dp`.

**Untouched:** Backend code, Admin Web, QR functionality, patient sharing preferences, Height/Weight synchronization, scheduling, clinical records, authentication, and DB license/facility records.

---

## 1. Root Cause Analysis

### Primary Facility Synchronization
- **Source of truth:** `doctor_facilities` joined to `facilities` (`assignment_type = 'PRIMARY'`, `is_active = true`).
- **Production DB audit (read-only):** All `14` active rows in `doctor_facilities` have `assignment_type = 'PRIMARY'`, `is_active = true`, non-null facility names, and `facilities.is_deleted = false`. (`71` non-deleted doctors have no active facility affiliation.)
- **Backend API:** `DoctorRepository.findProfileByUserId` (`doctor.repository.ts:37-43`) already includes active `facilities` with `facility.name`, and `DoctorService.mapDoctor` (`doctor.service.ts:134-149`) already returns `facilityName`, `name`, `assignmentType`, `isActive`, and `isPrimary`. **No backend change was required.**
- **Doctor App root cause:**
  1. `DoctorService.getMyProfile()` and `updateDoctorProfile()` (`careid_api_services.dart`) called `_session.saveDoctorProfile(...)` **without passing `facility: profile.primaryFacilityName ?? ''`**, so the assigned Primary Facility was never persisted in session cache for app restarts or initial render.
  2. `DoctorProfile.primaryFacility` / `primaryFacilityName` (`api_models.dart`) did not skip entries without a usable name or fall back to nested `f['facility']['name']`.
  3. `DoctorProfileScreen` (`doctor_profile_screen.dart`) displayed `'$specialty • Primary'` even when no hospital was assigned and did not ignore placeholder `'No primary hospital affiliated'` arguments.

### 360dp Overflow
- **Exact overflowing widget:** `patient_profile_screen.dart:1123:36` — the `Row` inside the Patient Profile **verification badge pill** rendered `Text(badge.label)` without a `Flexible` wrapper, overflowing by `28px` on `360dp` screens under wider font metrics.

---

## 2. Modified Files

### Doctor App (`D:\careid\CAREID_doctor_app`)
- `lib/data/models/api_models.dart`
  - Added `_extractFacilityName` supporting `facilityName`, `name`, and nested `facility.name`.
  - Updated `primaryFacility` to prefer active `PRIMARY` affiliations with a non-empty name (falling back to any active affiliation with a non-empty name) and ignore inactive rows.
- `lib/data/services/careid_api_services.dart`
  - Persisted `facility: profile.primaryFacilityName ?? ''` in `saveDoctorProfile` inside both `getMyProfile()` and `updateDoctorProfile()` (clearing stale values when an affiliation is removed).
- `lib/features/profile_settings/doctor_profile_screen.dart`
  - Removed the entire red **License Status** card (`License Status` heading, `Verified Active Medical License`, `Renew Now` button, background, and trailing spacing).
  - Preserved the **Medical License** card, **Medical Council Registration**, **More information** button, and verified doctor badge.
  - Updated hospital display logic so `'No primary hospital affiliated'` shows cleanly without `• Primary`, while assigned facilities show `'$specialty • Primary'`.
- `lib/features/patients/patient_profile_screen.dart`
  - Wrapped `Text(badge.label)` inside the verification badge pill in `Flexible(child: Text(..., softWrap: true))` to eliminate the `28px` `360dp` overflow cleanly without clipping or shrinking text.

### Tests Added / Verified
- `test/doctor_profile_facility_and_license_test.dart` (new — `7/7 PASS`)
- `test/patient_profile_sharing_visibility_test.dart` (verified — `7/7 PASS`)

---

## 3. Test Results

| Suite | Before | After |
|---|---|---|
| `test/patient_profile_sharing_visibility_test.dart` | `5/7 PASS` (`360dp` ON/OFF failed with `28px` overflow) | **`7/7 PASS`** (`360dp`, `393dp`, `412dp` — **0 overflows**) |
| `test/doctor_profile_facility_and_license_test.dart` | — | **`7/7 PASS`** (single PRIMARY, multiple w/ PRIMARY, none, inactive, nested `facility.name`, License card absent, empty state) |
| `flutter analyze` (4 modified files) | — | **`0` errors** (6 pre-existing unrelated infos/warnings) |

---

## 4. Production Deployment & Device Verification

- **Backend:** No changes required; existing production API already returns active `facilities` on `GET /doctors/me`.
- **Doctor App APK Built & Installed:**
  - Package: `com.careid.doctor`
  - Version: `versionName=1.0.0`, **`versionCode=2017`** (incremented from `2016`)
  - API Base URL: `https://careapi.vnvision.in/api/v1` (`USE_LOCAL_BACKEND=false`)
  - Size: `41.5 MB` (ARM64 release)
  - Installed in place via `adb -s 0025565BN000479 install -r` (app data and production signing certificate `[47bf44d9]` preserved).
  - Launched cleanly on device `0025565BN000479`.

---

## 5. Unverified Items
- Live manual UI inspection of a logged-in doctor account on device `0025565BN000479` (verifying the exact rendered hospital name for a doctor who has an active `PRIMARY` row vs one of the `71` doctors with no active affiliation in `doctor_facilities`) was not performed automatically.
- Note: On production DB, `71` non-deleted doctors legitimately have **zero** active rows in `doctor_facilities`; for any of those accounts, Admin Web displays `Not assigned` and Doctor App displays `No primary hospital affiliated`.
