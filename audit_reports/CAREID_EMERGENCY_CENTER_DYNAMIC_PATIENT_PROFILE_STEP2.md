# CareID Patient App — Emergency Center Step 2 Report

**Date:** 2026-12-14  
**Scope:** STEP 2 — Dynamic Patient Profile Picture & Medical Details on Emergency Center (no extra features, SOS workflow untouched)  
**Environment:** Local integration backend (`http://127.0.0.1:3001/api/v1`, PostgreSQL `careid_integration_db`), Android device `0025565BN000479`

---

## 1. Phase 1 Audit — Hardcoded Values & Authoritative Sources

### Hardcoded Values Found in `emergency_center_page.dart`
| Element | Previously | Issue |
|---|---|---|
| Top app bar avatar | `Image.asset('assets/images/patient_avatar.png')` | Static hardcoded image |
| Medical ID card image (above name) | `Image.asset('assets/images/emergency_medical_card.png')` | Static stock badge photo (`DR. SARAH J. CHEN / EMERGENCY MEDICINE / ST. MARY'S HOSPITAL`) |
| Patient Name fallback | `'Authenticated Patient'` | Generic placeholder instead of `Not recorded` |
| DOB | `'DOB: ${store.dateOfBirth}'` | Blank when missing |
| Blood Group | `'Blood: ${store.bloodGroup}'` | Blank when missing |
| Allergies | `store.isTestMode ? ['Penicillin', 'Peanuts'] : []` and `'No known allergies recorded'` | Hardcoded demo allergies & misleading clinical statement on empty array `[]` |
| Organ Donor | `'Yes'` | Hardcoded; field does not exist in backend schema |
| Chronic Conditions | `store.isTestMode ? 'Type 1 Diabetes' : 'None recorded'` | Hardcoded demo condition & misleading clinical statement on empty array `[]` |

### Authoritative Backend Sources (No Backend/DB Changes Needed)
Verified against `backend/prisma/schema.prisma` (`PatientProfile`) and `GET /api/v1/patients/me/full`:

| Field | Authoritative Source | Value for `PhaseThreeA Synthetic54928981` |
|---|---|---|
| Patient Name | `PatientProfile.firstName` + `lastName` | `PhaseThreeA Synthetic54928981` |
| Profile Picture | `PatientProfile.photoUrl` via authenticated `CareIDAvatarImage` | `/api/v1/patients/me/photo/file/patient-aa2ede22-e198-4283-aa73-dbdfc3e01429-1796814403377-7fa570f1.png` (`200 OK`, `image/png`, `329,628` bytes) |
| Date of Birth | `PatientProfile.dateOfBirth` | `1990-01-01` → formatted `01/01/1990` |
| Blood Group | `PatientProfile.bloodGroup` | `O_POSITIVE` → formatted `O+` |
| Allergies | `PatientProfile.knownAllergies` | `[]` → displays `Not recorded` |
| Organ Donor | **Not present** in Prisma schema or API | Displays `Not recorded` |
| Medical Conditions | `PatientProfile.chronicConditions` | `[]` → displays `Not recorded` |

---

## 2. Files Modified / Added

- **Modified:** `D:\careid\CAREID_patient_app\lib\features\emergency\presentation\pages\emergency_center_page.dart`
  - Added `CareIDAvatarImage` (reused from Patient Profile screen; attaches `Authorization: Bearer <token>`, resolves relative `/api/v1/...` paths via `ApiConstants.baseUrl`, falls back gracefully to CareID initials/person placeholder).
  - Replaced hardcoded top app bar avatar and Medical ID card image with `CareIDAvatarImage` keyed by `ValueKey(...avatarAsset)` so updated photos refresh cleanly without stale cache.
  - Subscribed to `DemoPatientProfileStore` listener (with cleanup in `dispose()`) and added loading/error/retry state for profile fetch without exposing hardcoded values or another user's cached data.
  - Removed all hardcoded patient/medical fallbacks; displays `Not recorded` for missing fields (never `No known allergies` or `None recorded` from empty arrays `[]`).
  - Added optional `profileStore` parameter for isolated widget testing.
  - Left SOS button/modal, Emergency Contacts section (Step 1), Closest Facility, Get Directions, Share Emergency QR, and bottom navigation untouched.
- **Added:** `D:\careid\CAREID_patient_app\test\emergency_center_patient_profile_test.dart`
- **Backend / API changes:** None required (all needed fields already served by `/api/v1/patients/me/full` and `/api/v1/patients/me/photo/file/:filename`).

---

## 3. Verification Matrix

| Check | Status | Evidence |
|---|---|---|
| Backend `GET /patients/me/full` & photo endpoint auth | **PASS** | `200 OK`, `image/png`, `329,628` bytes with Bearer token |
| `flutter analyze` | **PASS** | `No issues found!` |
| `emergency_center_patient_profile_test.dart` | **PASS** | 5/5 passed (missing fields → `Not recorded`, no hardcoded values, dynamic rendering & reactive refresh, `360dp`/`393dp`/`412dp` no overflow) |
| `emergency_center_contacts_test.dart` (Step 1 regression) | **PASS** | 7/7 passed (12/12 total) |
| Local debug APK build & `adb install -r` on `0025565BN000479` | **PASS** | `Success`, preserved existing `PhaseThreeA Synthetic54928981` session |
| Physical Android — Profile picture matches Profile/Home | **PASS** | Screenshots `ec_step2_top.png` and `ec_step2_details.png` display uploaded photo in both top bar avatar and Medical ID card |
| Physical Android — Name, DOB, Blood Group from DB | **PASS** | `PhaseThreeA Synthetic54928981`, `DOB: 01/01/1990`, `Blood: O+` |
| Physical Android — Missing clinical fields safe | **PASS** | `Allergies: Not recorded`, `Organ Donor: Not recorded`, `Condition: Not recorded` |
| Physical Android — No layout overflow | **PASS** | Clean layout across scrolled captures |
| Physical Android — Update photo via Profile screen & verify refresh | **NOT VERIFIED** | Not mutated to avoid altering existing synthetic record photo |

---

## 4. Captured Screenshots (Local Scratch)
- Before (Step 1): `scratch/ec_scroll.png` (showed stock `DR. SARAH J. CHEN` badge image above patient name)
- After (Step 2): `scratch/ec_step2_top.png`, `scratch/ec_step2_details.png`, `scratch/ec_step2_card.png` (shows authenticated patient photo, dynamic details, and `Not recorded` for empty/missing fields)

---

## 5. Remaining Notes
- Minor pre-existing Step 1 cosmetic detail spotted in empty-state capture `ec_step2_card.png`: the empty-state button renders `+ + Add Emergency Contact` (an `Icons.add` icon paired with a leading `+` in the label text). Safe to tidy in a future polish pass; left out here to keep Step 2 strictly scoped.
