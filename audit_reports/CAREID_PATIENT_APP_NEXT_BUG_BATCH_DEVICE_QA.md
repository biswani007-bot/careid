# CareID Patient App — Final Bug Fix Batch Physical Device QA Report

**Date:** 2026-12-16  
**Project:** `D:\careid\CAREID_patient_app`  
**Local Backend:** `http://127.0.0.1:3001/api/v1` (Verified healthy: `HTTP 200`, tunneled via `adb -s 0025565BN000479 reverse tcp:3001 tcp:3001`)  
**Physical Android Device:** `0025565BN000479` (`A001T` / `GalaxianIND`, Android 16 / API 36)  
**APK Installed:** `D:\careid\CAREID_patient_app\build\app\outputs\flutter-apk\app-debug.apk` (`Performing Streamed Install -> Success`)  
**Authenticated Session Preserved:** `PhaseThreeA Synthetic54928981` (`com.example.care_id_doctor_app`)  
**Evidence Directory:** `D:\careid\audit_reports\evidence\patient_app_next_bug_batch\`

---

## 1. Live Device QA Summary

| Issue | Expected Result | Status | Device & Test Evidence |
|---|---|---|---|
| **Bug #1 — Offer History** | `Demo Toggle` removed | **PASS** | `16_offer_history.png` — Verified no `Demo Toggle` button in Offer History; `final_bug_batch_test.dart` passed. |
| **Bug #2 — Pet Records DB text** | `PostgreSQL DB` technical text removed | **PASS** | `01_pet_records.png` — Displays `Synced with CareID`; no `PostgreSQL DB` text. |
| **Bug #3 — Add Pet buttons** | Only one primary Add Pet action | **PASS** | `01_pet_records.png` — Duplicate header `+ Add Pet` removed; only single primary `Register Pet` FAB remains. |
| **Bug #4 — Add Pet species** | No default `Avian (Bird)` / `'DOG'` preselection | **PASS** | `02_add_pet.png` — Species dropdown defaults to `Select Pet Type`; no `Avian (Bird)` preselection. |
| **Bug #5 — Appointment Booking** | Correct Step 1–4 numbering | **PARTIAL** *(Device)* / **PASS** *(Widget Test)* | `10_book_step1_recipient.png`, `11_book_step2_type.png` (`STEP 2 OF 4`), `12_book_step3_datetime.png` (`Step 3 of 4`) verified on device. Step 4 could not be reached in-app because `Dr. Sarah Jenkins, MD` had `0 Slots Open` on Dec 16–17; `STEP 4 OF 4` verified in `final_bug_batch_test.dart`. |
| **Bug #6 — Dental/Vision filters** | Existing `Lab Reports` & `Immunizations` chips preserved unchanged (Client requirement) | **NOT APPLICABLE** | `05_dental_records.png`, `07_vision_records.png` — `Lab Reports` and `Immunizations` filter chips verified preserved and untouched. |
| **Bug #7 — Cash Discount Requests** | Readable facility labels (`Hospital`, `Clinic`, `Specialty Center`) | **PASS** | `17_cash_discount_options.png` — Filter chips and cards display `Hospital`, `Clinic`, `Specialty Center`, and `Hospital • Metro City, Central`. |
| **Bug #8 — Login wording** | `"Don't have an account? "` (EN & ESP) | **PARTIAL** *(Widget Test only)* | Verified in `final_bug_batch_test.dart` and `app_locale_manager.dart` (`"Don't have an account? "` / `'¿No tienes una cuenta? '`). Not opened on device because logging out would reset the preserved authenticated session. |
| **Fix A — Messages header** | Authenticated patient avatar & untruncated subtitle | **PASS** | `09_messages_chat.png` — Header displays `PhaseThreeA Synthetic54928981`'s actual profile photo and full subtitle `'Securely communicate with your care team'`. |
| **Fix B — Profile Version** | Installed version only, without environment suffix | **PASS** | `13_profile_version.png` — Profile Hub displays `v1.0.0` without `(Local Integration)` or `(Production)`. |
| **Bug #9 — Records Last Sync** | Actual successful synchronization timestamp (`RecordsSyncTracker`) | **PASS** | `04_health_records_landing.png`, `05_dental_records.png`, `06_medical_records.png`, `07_vision_records.png` (`Last Sync: Just now`); `14_records_spanish_sync.png` (`Última sinc.: Ahora mismo`); `15_failed_refresh_preserves_sync.png` (failed refresh with `adb reverse` removed preserved `Ahora mismo`); plus `RecordsSyncTracker` unit/widget tests in `final_bug_batch_test.dart`. |

---

## 2. Detailed Verification Results

### A. Static Analysis & Automated Tests
- **`flutter analyze`** (21 modified/new files): **0 errors** (91 pre-existing info/warning lints only).
- **`flutter test`** targeted suites: **34/34 passed** (`00:08 +34: All tests passed!`):
  - `test/final_bug_batch_test.dart`
  - `test/bugs_11_to_15_and_doctor_chat_test.dart`
  - `test/bugs_6_to_10_regression_test.dart`
  - `test/patient_p1_fixes_test.dart`
  - `test/family_member_photo_test.dart`

### B. Last Sync Thorough Verification (Step 5)
1. **Successful backend fetch**: `Record Details`, `Medical Records`, `Dental Records`, and `Vision Records` all displayed `Just now` immediately following backend HTTP 200 completion.
2. **Failed request preservation**: Temporarily removing `adb reverse tcp:3001` and triggering pull-to-refresh on `Medical Records` preserved the prior successful timestamp (`Ahora mismo`) without clearing or resetting it (`15_failed_refresh_preserves_sync.png`).
3. **Spanish localization**: Switching language to `ESP` on Profile Hub rendered `Última sinc.: Ahora mismo` on `Record Details` and `Medical Records` (`14_records_spanish_sync.png`, `15_failed_refresh_preserves_sync.png`).
4. **Account & Subject scoping**: Scoped persistence (`accountId::subjectKey::datasetKey`), logout cleanup (`SessionCleanup`), and relative time formatting (`Just now`, `Xm ago`, `Xh ago`, `Xd ago`) verified via `RecordsSyncTracker` tests in `test/final_bug_batch_test.dart`.

### C. Responsive & Regression Checks (Step 6)
- Inspected all captured mobile screens (`00_launch.png` through `17_cash_discount_options.png`) on `A001T` (Android 16):
  - Zero layout overflow, header clipping, or misaligned buttons.
  - Bottom navigation bar (`Home`, `Records`, `Doctor`, `Profile` + center Scan FAB) renders cleanly across all tab views.
  - Authenticated patient avatar renders consistently on Home, Records, Offer History, and Messages.
  - No additional source fixes were required during live QA.

---

## 3. Screenshot Evidence Index
All screenshots captured from physical device `0025565BN000479` under `D:\careid\audit_reports\evidence\patient_app_next_bug_batch\`:
- `00_launch.png` — Home Dashboard (`PhaseThreeA Synthetic54928981`, real profile avatar)
- `01_pet_records.png` — Pet Records (`Synced with CareID`, single `Register Pet` FAB)
- `02_add_pet.png` — Add Companion (`Select Pet Type`, no `Avian (Bird)` default)
- `03_records_landing.png` — Record Details hub
- `04_health_records_landing.png` — My Health Records (`Last Sync: Just now`)
- `05_dental_records.png` — Dental Records (`Last Sync: Just now`, `Lab Reports` & `Immunizations` preserved)
- `06_medical_records.png` — Medical Records (`Last Sync: Just now`)
- `07_vision_records.png` — Vision Records (`Last Sync: Just now`, `Lab Reports` & `Immunizations` preserved)
- `08_doctor_hub.png` — Find Doctors
- `09_messages_chat.png` — Messages / Doctor Chat (authenticated avatar & full subtitle)
- `10_book_step1_recipient.png` — Appointment Booking Step 1 (Recipient)
- `11_book_step2_type.png` — Appointment Booking (`STEP 2 OF 4`)
- `12_book_step3_datetime.png` — Appointment Booking (`Step 3 of 4`)
- `13_profile_version.png` — Profile Hub (`Version: v1.0.0`, no env suffix)
- `14_records_spanish_sync.png` — My Health Records in Spanish (`Última sinc.: Ahora mismo`)
- `15_failed_refresh_preserves_sync.png` — Medical Records after failed refresh (preserves `Ahora mismo`)
- `16_offer_history.png` — Offer History (no `Demo Toggle`)
- `17_cash_discount_options.png` — Cash Discount Requests (`All Types`, `Hospital`, `Clinic`, `Specialty Center`)

---

## 4. Remaining Scope Notes
- **Bug #5 Step 4 on device**: Step 4 (`STEP 4 OF 4`) could not be reached interactively on-device because `Dr. Sarah Jenkins, MD` had `0 Slots Open` on Dec 16–17; verified in `test/final_bug_batch_test.dart`.
- **Bug #8 on device**: Login screen was not opened on-device to comply with the requirement not to reset/log out the preserved authenticated session; verified in `test/final_bug_batch_test.dart`.
